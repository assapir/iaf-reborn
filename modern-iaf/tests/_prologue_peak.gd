# Dev helper (not run by tools/test.sh): how many missiles are in the prologue's sky at once (The Great Drone Night,
# modern-iaf/docs/campaign-plan.md §13.2, §16.6). The compiled mission flown with the jet held over the CAP station,
# every PEAK_EVERY s (default 5) of the night: the threats alive (drones and cruise missiles, ballistic missiles) and
# the missiles in the air (our batteries' interceptors, any other), then the peak of their sum and when.
# PEAK_END: the mission s to stop at (default 3000: past wave 3d). PEAK_EDIT tries other wave figures without a
# compile: "A1:live=20,interval_s=20/3a:at_s=2160" (any number field of a compiled wave). PEAK_KILLS=<s>: from then on
# each threat brought down is printed with its place (world east, north, height).
#   IAF_DEFAULT_SETTINGS=1 godot --headless --audio-driver Dummy --fixed-fps 30 --path modern-iaf \
#     -s ../modern-iaf/tests/_prologue_peak.gd --log-file <temp>
# PEAK_SHOT (a real render, under the GPU lock, with --fixed-fps 30): stills of the mission's own sky from fixed
# cameras, "east,north,height above the ground,heading,pitch,lens deg", several split by ";"; the jet is held 4 km
# behind the first. Nothing is drawn until 20 s before PEAK_SHOT_FROM (the night runs at the CPU's pace); then each
# camera's still every PEAK_SHOT_EVERY s (default 0.5) to PEAK_SHOT_TO into PEAK_OUT/peak_<cam>_<t*10>.png, each
# printed with the count in the sky. PEAK_HOUR: the clock from then on (default the mission's); PEAK_CLOUDS: the
# clouds setting (default the "everything" preset's).
#   flock ~/.cache/iaf-gpu-bench.lock tools/godot_window.sh IAF_DEFAULT_SETTINGS=1 PEAK_SHOT=<cams> \
#     PEAK_SHOT_FROM=2190 PEAK_SHOT_TO=2230 PEAK_OUT=<dir> -- --log-file <temp> --fixed-fps 30 \
#     --resolution 1920x1080 --path modern-iaf -s ../modern-iaf/tests/_prologue_peak.gd
extends "res://tests/_promo_movie.gd"

var _cams: Array = []  # [eye world, heading, pitch, lens]
var _cam_i := 0


func run() -> void:
	await require_data()
	var s := settings()
	var id := sim_mission("great_drone_night")
	if id <= 0:
		print("NEEDS DATA: the prologue is not compiled (./modern-iaf-setup)")
		return
	check(load("res://flight/fly.gd").prepare(id), "prepared")
	var m: Dictionary = s.mission_files_override[0].data
	var raid_spec: Dictionary = m.sim.raid
	for part in _env("PEAK_EDIT", "").split("/", false):
		var kv := part.split(":")
		for w in raid_spec.waves:
			if String(w.id) == kv[0]:
				for f in kv[1].split(","):
					var p := f.split("=")
					w[p[0]] = float(p[1])
				print("edit %s: %s" % [kv[0], kv[1]])
	s.mission_files_override = [{"name": s.mission_files_override[0].name, "data": m}]
	s.invulnerable = true
	var shot := _env("PEAK_SHOT", "")
	if shot != "":
		var pre: Dictionary = load("res://shared/util/pref_choices.gd").preset("everything")
		for k in pre:
			s.set(k, pre[k])
		s.show_info = false
		if _env("PEAK_CLOUDS", "") != "":
			s.clouds = _env("PEAK_CLOUDS", "")
		s.language = "en"
		s.blackbox = false
		s.ignore_close = true
	tv = await start_mission(id)
	var raid: Node = tv.addon.get_node_or_null("Raid")
	check(raid != null, "the raid's flow")
	if raid == null:
		return
	var hold: Array = raid_spec.station
	var shot_from := float(_env("PEAK_SHOT_FROM", "0"))
	var shot_to := float(_env("PEAK_SHOT_TO", "0"))
	var shot_every := float(_env("PEAK_SHOT_EVERY", "0.5"))
	var out := _env("PEAK_OUT", OS.get_temp_dir())
	if shot != "":
		for c in shot.split(";", false):
			var f := c.split(",")
			_cams.append([Vector3(float(f[0]), float(f[1]), float(f[2])), float(f[3]), float(f[4]), float(f[5])])
		var h := deg_to_rad(float(_cams[0][1]))
		hold = [_cams[0][0].x - 4000.0 * sin(h), _cams[0][0].y - 4000.0 * cos(h)]
		DirAccess.make_dir_recursive_absolute(out)
		_view(false)
		_no_hud = true
		RenderingServer.frame_pre_draw.connect(_pre_draw)
		root.disable_3d = true
	_hold(hold)
	var end := float(_env("PEAK_END", "3000")) if shot == "" else shot_to
	var every := float(_env("PEAK_EVERY", "5"))
	var kills_from := float(_env("PEAK_KILLS", "-1"))
	var best := [0, 0.0, []]
	var most := [0, 0, 0, 0]
	var next := 0.0
	var next_shot := shot_from
	var states := {}
	var drawn := false
	var t0 := Time.get_ticks_msec()
	while tv.runtime.now < end:
		await process_frame
		var now: float = tv.runtime.now
		if kills_from >= 0.0 and now >= kills_from:
			_kills(states, now)
		if shot != "" and not drawn and now >= shot_from - 20.0:
			drawn = true
			root.disable_3d = false
			if _env("PEAK_HOUR", "") != "":
				_hour(float(_env("PEAK_HOUR", "")))
			for c in _cams:
				c[0].z += _ground(c[0])
		if shot != "" and now >= next_shot and now <= shot_to:
			next_shot += shot_every
			await _shoot(out, now)
		if raid.flow == null or now < next:
			continue
		next = now + every
		_hold(hold)
		var c := _count()
		for i in 4:
			most[i] = maxi(most[i], c[i])
		var sum := _sum(c)
		print("PEAK t %4.0f s: drones %d ballistic %d interceptors %d other %d = %d" % ([now] + c + [sum]))
		if sum > best[0]:
			best = [sum, now, c]
		if raid.flow.ended():
			break
	print(
		(
			"PEAK most at once: %d at %.0f s %s; each's most %s (%.0f s wall)"
			% [best[0], best[1], best[2], most, (Time.get_ticks_msec() - t0) / 1000.0]
		)
	)
	check(best[0] > 0, "missiles in the sky")
	if shot != "":
		RenderingServer.frame_pre_draw.disconnect(_pre_draw)


## The shot's cameras see to the exo intercepts (Arrow 3's, about 160 km up and 150 km away): far plane 400 km.
func _pre_draw() -> void:
	super()
	if _cam_fn.is_valid() and is_instance_valid(_cam):
		_cam.far = 400000.0


## A still from each camera, each printed with the count in the sky.
func _shoot(out: String, now: float) -> void:
	var c := _count()
	for i in _cams.size():
		_cam_i = i
		_cam_fn = func():
			var k: Array = _cams[_cam_i]
			return [_locw(k[0]), _locw(k[0] + _dir(k[1], k[2]) * 1000.0), k[3]]
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		var img := root.get_texture().get_image()
		img.convert(Image.FORMAT_RGB8)
		var f := out.path_join("peak_%d_%05d.png" % [i, int(now * 10.0)])
		img.save_png(f)
		print("SHOT %s at %.1f s: %d in the sky %s" % [f.get_file(), now, _sum(c), c])


## The jet put back 6 km up over `at` (east, north), flying north (left alone it wanders into the ground).
func _hold(at: Array) -> void:
	tv.rig.position = tv.world_to_scene(Vector3(at[0], at[1], 6000.0))
	var v: Vector3 = tv.weapons.Terrain.dir_to_scene(Vector3(0, 1, 0)) * 200.0
	tv.flight.start(settings().own_dir(), tv.player.fm_section, tv.rig.position, Vector3.ZERO, v, airborne_flags())
	tv.gear_down = false
	tv.throttle = 0.8


## Each threat brought down since the last call, printed with its place.
func _kills(states: Dictionary, now: float) -> void:
	for e in tv.runtime.entities.values():
		var k := String(e.key)
		if not (k.begins_with("drone:") or k.begins_with("ballistic:")):
			continue
		if int(e.state) >= 3 and int(states.get(k, 0)) < 3:
			var w: Vector3 = e.world
			print("KILL %s at %.1f s: E %.0f N %.0f, %.0f m up" % [k, now, w.x, w.y, w.z])
		states[k] = int(e.state)


## [drones and cruise missiles alive, ballistic missiles alive, our batteries' interceptors, other missiles].
func _count() -> Array:
	var c := [0, 0, 0, 0]
	for e in tv.runtime.entities.values():
		if int(e.get("state", 0)) >= 3:
			continue
		var k := String(e.key)
		if k.begins_with("drone:"):
			c[0] += 1
		elif k.begins_with("ballistic:"):
			c[1] += 1
	for mi in tv.weapons.missiles:
		if is_instance_valid(mi):
			c[2 if mi.get_meta("owner", {}).get("vertical", false) else 3] += 1
	return c


static func _sum(c: Array) -> int:
	return c.reduce(func(a, b): return a + b, 0)


## A unit vector at `heading` (deg from north) and `pitch` (deg up), world.
static func _dir(heading: float, pitch: float) -> Vector3:
	var h := deg_to_rad(heading)
	var p := deg_to_rad(pitch)
	return Vector3(sin(h) * cos(p), cos(h) * cos(p), sin(p))
