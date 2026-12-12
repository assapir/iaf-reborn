# Dev helper (not run by tools/test.sh): showcase stills of the Epic Fury map (modern-iaf/docs/terrain.md §18), a
# four-ship of Adirs over it (ramon_four_ship with every jet the Adir, as _promo_movie.gd's four-ship, whose director
# this extends; the wingmen in the AI's own slots, flight.rs). Every setting on (the "everything" preset), no HUD in
# the outside views. Each shot: the flight put in the air RUN_IN short of its place, in its formation and spacing,
# settled on the way in, then one still with the lead over the place: SHOW_OUT/showcase_<name>.png.
# SHOW_SHOTS=name,... takes those only. Needs `iaf-sim terrain-iran`. A real render, one at a time:
#   flock ~/.cache/iaf-gpu-bench.lock tools/godot_window.sh IAF_DEFAULT_SETTINGS=1 SHOW_OUT=<dir> -- \
#     --log-file <temp> --resolution 2560x1440 --path modern-iaf -s ../modern-iaf/tests/_epic_fury_showcase.gd
extends "res://tests/_promo_movie.gd"

## name: [UTM 36N east, north (m), height above the ground (m), heading (grid deg), hour, formation, camera, and
## optionally the date "YYYY-MM-DD": its sun and its snow (time_of_day.gd snow_line)]. Cameras:
## "sun" (behind the flight, looking at it toward the low sun), "side" (abeam on the sun's side, long lens),
## "side_low" (abeam, a little behind and above), "close" (on the sun's side, near and ahead: the echelon fills the
## frame, each jet clear of the next), "above" (on the sun's side and above, looking down at the flight and the
## ground beyond it), "ahead" (ahead of the flight and above it, looking back the way it came), "cockpit" (the lead's,
## the head turned left).
## How far short of a shot's place the flight is put in the air (m): more than it flies while it settles in its slots
## (20 s, then up to 150 s, at HOLD_SPEED).
const RUN_IN := 45000.0
const SHOTS := {
	"zagros_morning": [1785344, 3873280, 2000, 110, 6.4, "echelon_right", "sun"],
	"zagros_cockpit": [1785344, 3873280, 1800, 120, 6.6, "echelon_left", "cockpit"],
	"iraq_sunset": [1342155, 3687492, 1200, 270, 17.25, "fingertip", "sun"],
	"kermanshah_valley": [1836544, 3865600, 700, 155, 8.0, "echelon_right", "side_low"],
	"border_high": [770000, 3520000, 8500, 80, 9.5, "fingertip", "ahead"],
	"echelon_side": [1800000, 3860000, 1500, 300, 16.0, "echelon_right", "side"],
	"zagros_snow": [1812000, 3895000, 1800, 75, 7.3, "echelon_left", "side", "2026-04-05"],
	"zagros_snow_sun": [1805000, 3893000, 1800, 80, 7.0, "echelon_right", "sun", "2026-03-05"],
	"kermanshah_town": [1799160, 3888669, 500, 120, 9.0, "fingertip", "side_low", "2026-03-05"],
	# The Caspian off Rasht, looking north over the sea where WorldCover has no tile (terrain.md §18.6).
	"caspian_gap": [2074000, 4345000, 6000, 0, 11.0, "fingertip", "above"],
	"tehran_night": [2159756, 4108045, 1200, 90, 19.5, "echelon_right", "side_low", "2026-03-05"],
	# Alvand (3,574 m) 14 km north-east of the flight over the Tuyserkan valley, in the late afternoon sun: the camera
	# on the flight's sunny south-west side looks at the range. April: snow on the crests only.
	"alvand_side": [1918596, 3935108, 1300, 306, 17.6, "echelon_left", "side", "2026-04-05"],
	"alvand_close": [1918596, 3935108, 1300, 306, 17.6, "echelon_left", "close", "2026-04-05"],
	"alvand_above": [1918596, 3935108, 1300, 306, 17.6, "echelon_right", "above", "2026-04-05"],
	# The towns' buildings, the flight 2 km from the town's centre at 700 m: heading west, the camera on its sunny
	# south side looking north across the town; _alvand: heading north-west up the valley in the afternoon, the camera
	# south-west of it, Tuyserkan below and Alvand's snow beyond (14 km north).
	"town_tuyserkan": [1923349, 3931321, 700, 270, 10.5, "echelon_right", "above", "2026-04-05"],
	"town_tuyserkan_alvand": [1922349, 3931589, 700, 300, 16.0, "echelon_right", "side_low", "2026-04-05"],
	"town_hamadan": [1925198, 3960612, 700, 270, 10.5, "echelon_right", "above", "2026-04-05"],
	# A town from farther off: the flight 3.5 km south of Tuyserkan's centre, the camera looking north across 2–5 km of
	# its streets (the buildings' far model, the Far towns rule past 2.5 km).
	"town_tuyserkan_far": [1923349, 3929821, 700, 270, 10.5, "echelon_right", "above", "2026-04-05"],
}


func run() -> void:
	if DisplayServer.get_name() == "headless":
		check(false, "needs a window")
		return
	if not settings().has_converted("terrain/iran/meta.json"):
		check(false, "the Epic Fury map is built (iaf-sim terrain-iran)")
		return
	await require_data()
	_fly = load("res://flight/fly.gd")
	var out := _env("SHOW_OUT", OS.get_temp_dir())
	DirAccess.make_dir_recursive_absolute(out)
	var want := OS.get_environment("SHOW_SHOTS").split(",", false)
	var s := settings()
	var p: Dictionary = load("res://shared/util/pref_choices.gd").preset("everything")
	for k in p:
		s.set(k, p[k])
	s.show_info = false
	s.language = "en"
	s.invulnerable = true
	s.blackbox = false
	s.ignore_close = true
	RenderingServer.frame_pre_draw.connect(_pre_draw)
	AudioServer.set_bus_mute(AudioServer.get_bus_index("IafSpeech"), true)
	await _adirs()
	for n in SHOTS:
		if want.is_empty() or n in want:
			await _shot(n, SHOTS[n], out)
	RenderingServer.frame_pre_draw.disconnect(_pre_draw)
	tv.queue_free()
	await frames(3)


## ramon_four_ship with all four jets the Adir (sim.bdb Objects 3), the player's Kidon 1-1 too.
func _adirs() -> void:
	var s := settings()
	var id := sim_mission("ramon_four_ship")
	_fly.prepare(id)
	var m: Dictionary = s.mission_files_override[0].data
	for e in m.entities.items:
		if int(e.get("0x2c6", -1)) == SUFA:
			e["0x2c6"] = ADIR
	_fly.set_jet(m)
	_fly.arm(m, s.load_json("res://data/missions/ramon_four_ship.json"))
	await _start(id)
	print("four-ship: %s" % [_jets().map(func(e): return "%s %s" % [e.name, e.get("unit", "?")])])


func _shot(shot: String, d: Array, out: String) -> void:
	var at := Vector3(d[0], d[1], 0)
	var date := (String(d[7]) if d.size() > 7 else "").split("-")
	TimeOfDay.year = int(date[0]) if date.size() == 3 else 0
	if date.size() == 3:
		TimeOfDay.day = IafFreeCombat.day_of_year(TimeOfDay.year, int(date[1]), int(date[2]))
		TimeOfDay.utc_offset = IafFreeCombat.utc_offset(TimeOfDay.year, int(date[1]), int(date[2]))
	else:
		TimeOfDay.day = TimeOfDay.DAY
		TimeOfDay.utc_offset = TimeOfDay.UTC_OFFSET
	RenderingServer.global_shader_parameter_set("terrain_snow_line", TimeOfDay.snow_line())
	_hour(d[4])
	_view(false)
	_hold_agl = -1.0  # a low shot's stick hold off again
	# First high over the place (above every peak while its ground is not loaded: its height reads 0), then RUN_IN
	# short of it at the shot's height, the ground streamed: the flight settles in its slots on the way in, then flies
	# on until the lead is abeam the place (the still is taken there, whatever the settling took).
	await _in_air(5000.0, HOLD_SPEED, at, d[3])
	var h := deg_to_rad(float(d[3]))
	var fwd := Vector2(sin(h), cos(h))
	await _in_air(d[2], HOLD_SPEED, at - Vector3(fwd.x, fwd.y, 0) * RUN_IN, d[3])
	var ok := [
		_menu(["to:0", "formation", d[5]]),
		_menu(["to:0", "formation", "m:spacing", "close_up"]),
		_menu(["to:0", "formation", "m:spacing", "close_up"])
	]
	if float(d[2]) < 1000.0:
		_hold_agl = d[2]  # the stick holds the height over the ground (_promo_movie's low pass)
		tv.set_ap_switch(0, 0)
		tv.ai.flight_low(d[2])
	var fa = tv.ai.flight_ai
	await fly(tv, 20.0)
	var settled := func() -> bool: return [2, 3, 4].all(func(i): return float(fa.state(i).slot_error) < 4.0)
	await _until(settled, 150.0)
	var ahead := func() -> float:
		return (Vector2(at.x, at.y) - Vector2(tv.player_world().x, tv.player_world().y)).dot(fwd)
	check(ahead.call() > 0.0, "%s: the flight settled short of the place (RUN_IN)" % shot)
	print("menu %s, settled %.1f km short of the place" % [ok, ahead.call() / 1000.0])
	_hour(d[4])
	var jets := _jets()
	var cam: String = d[6]
	if cam == "cockpit":
		_view(true)
		tv.views.set_head(Vector2(deg_to_rad(-35.0), deg_to_rad(-4.0)))
	else:
		_cam_fn = _camera.bind(jets, cam, float(d[3]))
	await frames(90)  # the auto-exposure and the streaming settle
	await _until(func() -> bool: return ahead.call() <= 0.0, RUN_IN / HOLD_SPEED)
	var at_still := Vector2(tv.player_world().x - at.x, tv.player_world().y - at.y).length()
	check(at_still < 500.0, "%s: the still %.0f m from the place" % [shot, at_still])
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	var path := out.path_join("showcase_%s.png" % shot)
	check(img.save_png(path) == OK, "saved " + path)
	print(
		(
			"SHOT %s slots %s ground %.0f m"
			% [
				shot,
				[2, 3, 4].map(func(i): return snappedf(float(fa.state(i).slot_error), 0.1)),
				_ground(tv.player_world())
			]
		)
	)
	_cam_fn = Callable()


## The outside cameras (the cameras' frame: east, north, up about the floating origin): [eye, aim, lens deg].
func _camera(jets: Array, kind: String, heading: float) -> Array:
	var mid := Vector3.ZERO
	for e in jets:
		mid += _pos(e) / jets.size()
	var fr: Array = _flat(heading)  # [forward, right]
	match kind:
		"sun":
			var sun := _to_sun()
			var flat := Vector3(sun.x, sun.y, 0).normalized()
			# Behind the flight from the sun, a little to its right and below: the jets against the low sun.
			var eye: Vector3 = mid - flat * 260.0 + fr[1] * 40.0 + Vector3(0, 0, -12.0)
			return [eye, mid + Vector3(0, 0, 14.0), 30.0]
		"side", "side_low", "close", "above":  # abeam on the sun's side (the jets lit); low: farther, above, wider
			var sun := _to_sun()
			var s: Vector3 = fr[1] * signf(fr[1].dot(Vector3(sun.x, sun.y, 0)))
			if kind == "close":
				return [mid + s * 90.0 + fr[0] * 70.0 + Vector3(0, 0, 10.0), mid, 30.0]
			if kind == "above":
				return [mid + s * 120.0 + fr[0] * 20.0 + Vector3(0, 0, 38.0), mid, 34.0]
			if kind == "side_low":
				return [mid + s * 230.0 - fr[0] * 40.0 + Vector3(0, 0, 45.0), mid, 32.0]
			return [mid + s * 150.0 + fr[0] * 60.0 + Vector3(0, 0, 8.0), mid, 22.0]
		_:  # "ahead": the flight coming at the camera, the ground behind it to the horizon (the horizon high in the picture)
			return [mid + fr[0] * 220.0 + fr[1] * 40.0 + Vector3(0, 0, 18.0), mid + Vector3(0, 0, 4.0), 30.0]
