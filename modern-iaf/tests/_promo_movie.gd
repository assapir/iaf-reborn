# Dev helper (not run by tools/test.sh): the shots of Modern IAF's promotional short (the three playable jets: the
# Adir, the Sufa and the Barak; in the style of air-force and makers' commercials) from a scripted camera director,
# for Godot's movie writer. Each shot prints "SEG <n> <first frame> <last frame>" (process frames from the start: the
# movie's frames) to cut its clip from; between shots the picture is black (the loads, the waits). The shots by
# their number in the film:
#   1 the Adir's nose and canopy, long lens, dawn (on Nevatim's runway, Scramble's runway start), engine spooling up;
#   2 the Adir in silhouette against the sunrise, from low on the runway;
#   3 the Adir's cockpit: Start engine, the canopy coming down, the panoramic display lighting (nevatim_startup);
#   4 the Adir's take-off roll from the runway's edge, afterburner;
#   5 / 6 the Sufa / the Barak in the four-ship, long lens from a camera ship (ramon_four_ship: Kidon 1-1 the Sufa
#     flown, 1-2 the Barak, 1-3 the Adir, 1-4 a Sufa; in memory only);
#   7 the four-ship, the camera pulling back over the Negev;
#   8 the Re'em's boom from the Sufa's cockpit (the jet held on its station, as _refuel_shot.gd);
#   9 the HUD's lock on a MiG-29A ahead; 10 the Python 5 off the rail, the camera trailing it; 11 a hard break with
#     flares, from beside the wingtip; 12 a MiG-29A in the gun sight, a burst; 13 the four-ship's low pass overhead;
#   15 the Adir climbing into the sun (the title card over it: "Modern IAF" and "הזרוע הארוכה" in Heebo);
#   16 the Adir at night over Beersheba's lights.
# PROMO_SHOTS=1,2,... films those only (default all); PROMO_STILLS=<dir> also saves each shot's middle frame
# (<n>.png). A real render, one at a time:
#   flock ~/.cache/iaf-gpu-bench.lock tools/godot_window.sh IAF_DEFAULT_SETTINGS=1 -- --log-file <temp> \
#     --resolution 1920x1080 --path modern-iaf --write-movie <out.avi> --fixed-fps 30 \
#     -s ../modern-iaf/tests/_promo_movie.gd
extends "res://../tests/godot/base.gd"

const TimeOfDay := preload("res://shared/terrain/time_of_day.gd")
const FPS := 30.0
## Each shot's length filmed (s): longer than the cut, so the cut can pick its part.
const LEN := {
	1: 6.0,
	2: 6.0,
	3: 30.0,
	4: 7.0,
	5: 7.0,
	6: 6.0,
	7: 7.0,
	8: 120.0,
	9: 5.0,
	10: 5.0,
	11: 5.0,
	12: 4.0,
	13: 9.0,
	15: 9.0,
	16: 7.0
}
const DAWN := 6.1
const MORNING := 7.0
const NIGHT := 18.25
## The night shot's pose: over Beersheba heading north (as _nvg_shot.gd's), UTM m.
const NIGHT_AT := Vector3(668500, 3449000, 900)
## The low pass: south of Beersheba on its plain, heading north, LOW_AGL m above the ground (UTM m).
const LOW_AT := Vector3(664000, 3425000, 0)
const LOW_AGL := 150.0
## The receiver's head for the boom (deg; _refuel_shot.gd HEAD_BOOM).
const HEAD_BOOM := Vector2(-12.0, 58.0)
## sim.bdb's Objects ids (data/db/units/*.json "number").
const SUFA := 1
const BARAK := 2
const ADIR := 3

var tv: Node
## flight/fly.gd, loaded at the run (it needs the Settings autoload).
var _fly: GDScript
var _cam: Camera3D
## The shot's camera: a Callable giving [eye, look, fov] (world, deg) or a Transform3D and fov; empty: the game's.
var _cam_fn := Callable()
var _black: ColorRect
var _title: Control
var _want: Array = []
var _stills := ""
var _tk: Node
var _rc := Vector3.ZERO
## The height above the ground the stick holds, m (-1: none).
var _hold_agl := -1.0


func run() -> void:
	if DisplayServer.get_name() == "headless":
		check(false, "needs a window")
		return
	await require_data()
	_fly = load("res://flight/fly.gd")
	for x in OS.get_environment("PROMO_SHOTS").split(",", false):
		_want.append(int(x))
	_stills = OS.get_environment("PROMO_STILLS")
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
	var top := CanvasLayer.new()
	top.layer = 128
	root.add_child(top)
	_black = ColorRect.new()
	_black.color = Color.BLACK
	_black.set_anchors_preset(Control.PRESET_FULL_RECT)
	top.add_child(_black)
	_title = _make_title()
	top.add_child(_title)
	RenderingServer.frame_pre_draw.connect(_pre_draw)
	if _any([3]):
		await _adir_startup()
	if _any([1, 2, 4, 15]):
		await _adir_runway()
	if _any([5, 6, 7, 8, 9, 10, 11, 12, 13]):
		await _four_ship()
	if _any([16]):
		await _night()
	RenderingServer.frame_pre_draw.disconnect(_pre_draw)
	if is_instance_valid(tv):
		tv.queue_free()
	await frames(3)


func _any(ns: Array) -> bool:
	return _want.is_empty() or ns.any(func(n): return n in _want)


# --- The director --------------------------------------------------------------------------------------------------


## Films shot `n` for its LEN: `cam` the camera (see _cam_fn; empty: the game's own view), `each` called each frame
## with the frame's index. Skipped when PROMO_SHOTS leaves it out.
func _film(n: int, cam: Callable, each := Callable(), secs := -1.0, still := -1) -> void:
	if not _any([n]):
		return
	_cam_fn = cam
	var count := int((LEN[n] if secs < 0.0 else secs) * FPS)
	var f0 := Engine.get_process_frames()
	_black.visible = false
	for i in count:
		if each.is_valid():
			if each.call(i) == true:  # the shot's own end
				break
		if i == (count / 2 if still < 0 else still) and _stills != "":
			RenderingServer.frame_post_draw.connect(_still.bind(n), CONNECT_ONE_SHOT)
		await process_frame
	print("SEG %d %d %d" % [n, f0, Engine.get_process_frames()])
	_black.visible = true
	_cam_fn = Callable()


func _still(n: int) -> void:
	var img := root.get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	img.save_png(_stills.path_join("%d.png" % n))


func _pre_draw() -> void:
	if _hold_agl > 0.0 and is_instance_valid(tv):
		# The height above the ground held by the stick (low over the plain).
		var me: Vector3 = tv.player_world()
		var vs: float = float(Vector3(tv.flight.state().velocity).y)
		var err: float = _ground(me) + _hold_agl - me.z
		var want := clampf(err * 0.1, -35.0, 35.0)  # the climb or descent asked, m/s
		tv.scripted_stick = Vector2(0.0, clampf(err * 0.002 + (want - vs) * 0.03, -0.35, 0.35))
	if not _cam_fn.is_valid() or not is_instance_valid(_cam) or not is_instance_valid(tv):
		return
	var r: Array = _cam_fn.call()
	var xf: Transform3D
	if r[0] is Transform3D:
		xf = r[0]
	else:
		var e3: Vector3 = tv.world_to_global(r[0])
		xf = Transform3D(Basis.looking_at(tv.world_to_global(r[1]) - e3, Vector3.UP), e3)
	_cam.global_transform = xf
	RenderingServer.camera_set_transform(_cam.get_camera_rid(), xf)
	_cam.set_perspective(float(r[-1]), 0.5, 60000.0)


## The view: the cockpit (its layer with the HUD shown) or the free camera (every overlay hidden).
func _view(cockpit: bool) -> void:
	tv.addon.ui.visible = false
	for c in tv.get_children():
		if c is CanvasLayer:
			c.visible = cockpit and c.name == "CockpitLayer"
	tv.in_cockpit = cockpit
	if cockpit:
		tv.views.set_cockpit(tv.views.COCKPIT)
	tv._apply_view()
	_cam = tv.chase


## The mission's clock at `h` o'clock (_night_sky_shot.gd).
func _hour(h: float) -> void:
	tv.runtime.misc["0x460"] = h * 3600.0 - tv.runtime.now
	tv._tod_t = -INF
	tv.cockpit.night = TimeOfDay.cockpit_night(tv.time_of_day())


## Toward the sun, world (east, north, up), from the scene's sun light.
func _to_sun() -> Vector3:
	var z: Vector3 = (tv.get_node("Sun") as DirectionalLight3D).global_basis.z
	return Vector3(z.x, -z.z, z.y).normalized()


func _flat(h_deg: float) -> Array:
	var h := deg_to_rad(h_deg)
	return [Vector3(sin(h), cos(h), 0), Vector3(cos(h), -sin(h), 0)]


func _ground(w: Vector3) -> float:
	var g = tv.mission_ground(w)
	return float(g) if g != null else 0.0


## The scripted stick let go: centred first (the autopilot keeps the last keyboard stick: autopilot.gd kb_stick).
func _let_go() -> void:
	tv.scripted_stick = Vector2.ZERO
	await frames(2)
	tv.scripted_stick = null


func _until(cond: Callable, s: float) -> bool:
	var t0: float = tv._sim_time
	while tv._sim_time - t0 < s:
		if cond.call():
			return true
		await process_frame
	return cond.call()


func _tap(k: Key, shift := false) -> void:
	for down in [true, false]:
		_key(k, down, shift)


func _key(k: Key, down: bool, shift := false) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.shift_pressed = shift
	e.pressed = down
	tv._unhandled_input(e)


func _start(id: int) -> void:
	if is_instance_valid(tv):
		tv.queue_free()
		await frames(3)
	tv = await start_mission(id)
	settings().mission_files_override = []
	tv.addon.rules = {}  # unscored
	tv.addon.out_dir = OS.get_temp_dir().path_join("promo-movie-%d" % OS.get_process_id())
	tv.addon.result = {"pass": true}
	_view(false)


## The title card: "MODERN IAF" and the Hebrew name under it, Heebo (the game's font), faded in by `_title_at`.
func _make_title() -> Control:
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.alignment = BoxContainer.ALIGNMENT_BEGIN
	var gap := Control.new()  # the title in the picture's upper third, the jet below it
	gap.custom_minimum_size = Vector2(0, 70)
	box.add_child(gap)
	var font := FontVariation.new()
	var wght: int = TextServerManager.get_primary_interface().name_to_tag("wght")
	font.base_font = (settings().display_font("ui") as FontVariation).base_font  # Heebo
	font.variation_opentype = {wght: 800}
	var thin := FontVariation.new()
	thin.base_font = font.base_font
	thin.variation_opentype = {wght: 500}
	for t in [["MODERN IAF", font, 150, 24], ["הזרוע הארוכה", thin, 84, 0]]:
		var l := Label.new()
		l.text = t[0]
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.add_theme_font_override("font", t[1])
		l.add_theme_font_size_override("font_size", t[2])
		l.add_theme_constant_override("outline_size", 0)
		l.add_theme_color_override("font_color", Color(1, 1, 1))
		l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.55))
		l.add_theme_constant_override("shadow_offset_y", 4)
		if t[3] > 0:
			l.add_theme_constant_override("line_spacing", -t[3])
		box.add_child(l)
	box.modulate.a = 0.0
	box.visible = false
	return box


# --- The Adir at Nevatim -------------------------------------------------------------------------------------------


## Shot 3: the cold Adir (nevatim_startup), the cockpit; Start engine brings the canopy down and lights the displays.
func _adir_startup() -> void:
	var id := sim_mission("nevatim_startup")
	_fly.prepare(id)
	await _start(id)
	_hour(DAWN)
	await ground_streamed(tv, 30000, 20)
	await fly(tv, 3.0)
	_view(true)
	tv.views.set_head(Vector2(deg_to_rad(-25.0), deg_to_rad(-18.0)))
	await fly(tv, 1.0)
	var go := func(i: int):
		if i == 15:
			tv._command([200, 0, 0])  # Start engine: every step at once
		return false
	await _film(3, Callable(), go)


## Shots 1, 2, 4 and 15: Scramble's runway start at Nevatim (the Adir lined up), at dawn.
func _adir_runway() -> void:
	var s := settings()
	var fc := {"flight": 2, "area": "Hatzerim", "home": "Nevatim", "seed": 7, "start": "runway"}
	var id := sim_mission("nevatim_free")
	_fly.prepare_free(id, fc)
	s.free_combat = fc
	await _start(id)
	_hour(DAWN)
	tv.brakes = true
	tv.throttle = 0.0
	tv._throttle_event()
	await ground_streamed(tv, 30000, 20)
	await fly(tv, 4.0)
	var w: Vector3 = tv.player_world()
	var fr: Array = _flat(float(tv.flight.state().heading))
	var fwd: Vector3 = fr[0]
	var right: Vector3 = fr[1]
	# 1: the nose and canopy from ahead-left, a long lens drifting; the engine spooling up.
	var spool := func(i: int):
		tv.throttle = clampf(i / 90.0, 0.0, 0.7)
		tv._throttle_event()
		return false
	var t := [0.0]
	var nose := func() -> Array:
		t[0] += 1.0 / FPS
		var eye: Vector3 = w + fwd * 70.0 - right * (32.0 - t[0] * 2.0) + Vector3(0, 0, 1.6)
		return [eye, w + fwd * 4.5 + Vector3(0, 0, 1.4), 6.5]
	await _film(1, nose, spool)
	# 2: low on the runway, the jet between the camera and the sun.
	var sun := _to_sun()
	var sflat := Vector3(sun.x, sun.y, 0).normalized()
	var sil := func() -> Array:
		t[0] += 1.0 / FPS
		var eye: Vector3 = w - sflat * 140.0 + Vector3(-sflat.y, sflat.x, 0) * (t[0] * 1.5) + Vector3(0, 0, 0.8)
		return [eye, w + Vector3(0, 0, 2.5), 16.0]
	await _film(2, sil)
	# 4: the roll; the camera at the runway's edge where the jet passes about 2.5 s into the shot.
	tv.throttle = 1.0
	tv._throttle_event()
	tv.brakes = false
	await fly(tv, 9.0)
	var st: Dictionary = tv.flight.state()
	var v: float = float(st.get("speed", 60.0))
	var at: Vector3 = tv.player_world() + fwd * (v * 3.0 + 40.0)
	var edge: Vector3 = at + right * 45.0
	edge.z = _ground(edge) + 1.2
	var roll := func() -> Array: return [edge, tv.player_world() + Vector3(0, 0, 1.5), 11.0]
	var rotate := func(_i: int):
		var kt: float = float(tv.flight.state().get("speed_kt", 0.0))
		tv.scripted_stick = Vector2(0.0, 0.35) if kt > 155.0 else null
		return false
	await _film(4, roll, rotate)
	# Into the climb: the gear up, a steady pitch held, then the title shot from behind, the sun beyond the jet.
	var climb := func(_i: int):
		var pitch: float = float(tv.flight.state().get("pitch", 0.0))
		tv.scripted_stick = Vector2(0.0, clampf((18.0 - pitch) * 0.04, -0.3, 0.3))
		return false
	for i in int(6.0 * FPS):
		climb.call(i)
		if i == 30:
			tv.gear_down = false
		await process_frame
	var title := func(i: int):
		climb.call(i)
		var a := clampf((i - 45) / 30.0, 0.0, 1.0)
		_title.visible = true
		_title.modulate.a = a
		return false
	var behind := func() -> Array:
		var j: Vector3 = tv.player_world()
		var to: Vector3 = _to_sun()
		var aw := Vector3(to.x, to.y, 0).normalized()
		var eye: Vector3 = j - aw * 110.0 + Vector3(0, 0, -18.0)
		eye.z = maxf(eye.z, _ground(eye) + 3.0)  # never under the ground just after the lift-off
		# The jet low in the picture, under the title.
		return [eye, j + to * 40.0 + Vector3(0, 0, 14.0), 24.0]
	await _film(15, behind, title)
	_title.visible = false
	await _let_go()


# --- The four-ship at Ramon ----------------------------------------------------------------------------------------


func _four_ship() -> void:
	var s := settings()
	var id := sim_mission("ramon_four_ship")
	var db: String = s.records_db()
	var rec := ProjectSettings.globalize_path("res://data/db/units/f16i.json")
	var lo: String = IafBriefing.put(rec, "", 2, "python-5", true)
	lo = IafBriefing.put(rec, lo, 3, "aim-120", true)
	IafPilotLog.set_loadout(db, s.pilot(), "f16i", lo)
	_fly.prepare(id)
	IafPilotLog.set_loadout(db, s.pilot(), "f16i", "")
	# Kidon 1-2 the Barak, 1-3 the Adir (the player's jet, the first, stays the Sufa).
	var m: Dictionary = s.mission_files_override[0].data
	var n := 0
	for e in m.entities.items:
		if int(e.get("0x2c6", -1)) == SUFA:
			n += 1
			if n == 2:
				e["0x2c6"] = BARAK
			elif n == 3:
				e["0x2c6"] = ADIR
	await _start(id)
	print("four-ship: %s" % [_jets().map(func(e): return "%s %s" % [e.name, e.get("unit", "?")])])
	_hour(MORNING)
	# Low over the flat Beersheba plain, heading north (the shots from 5 on keep the ground rushing by): put in the air
	# higher (a low start puts the AI jets on the ground: IafFlight.is_airborne_start), then down.
	await _in_air(900.0, 230.0, LOW_AT)
	_hold_agl = LOW_AGL
	tv.set_ap_switch(0, 0)  # PITCH: A/P OFF, the stick holds the height
	var fa = tv.ai.flight_ai
	_menu(["to:0", "formation", "fingertip"])
	_menu(["to:0", "formation", "m:spacing", "close_up"])
	await ground_streamed(tv, 30000, 10)
	await fly(tv, 40.0)
	var jets := _jets()
	var lead: Dictionary = tv.runtime.player_entity()
	if _any([13]):
		await _low_pass()
	# 5: the Sufa from the camera ship, long lens, ahead-right of the lead and above it, the ground rushing behind.
	await _film(5, _ship.bind(lead, Vector3(150.0, 70.0, 22.0), 7.5))
	# 6: the Barak (Kidon 1-2), from behind-left.
	var barak: Dictionary = jets[1] if jets.size() > 1 else lead
	await _film(6, _ship.bind(barak, Vector3(-120.0, -60.0, 12.0), 8.0))
	# 7: the four-ship, the camera pulling back and up.
	var pull := [0.0]
	var wide := func() -> Array:
		pull[0] = minf(pull[0] + 1.0 / FPS, 7.0)
		var k: float = pull[0] / 7.0
		var mid := Vector3.ZERO
		for e in jets:
			mid += tv.runtime._world_of(e) / jets.size()
		var fr: Array = _flat(float(tv.flight.state().heading))
		var d := lerpf(60.0, 900.0, k * k)
		return [mid - fr[0] * d * 0.6 + fr[1] * d * 0.5 + Vector3(0, 0, d * 0.45), mid, lerpf(45.0, 55.0, k)]
	await _film(7, wide)
	print("four-ship slots: %s" % [[2, 3, 4].map(func(i): return snappedf(float(fa.state(i).slot_error), 0.1))])
	_hold_agl = -1.0
	await _let_go()
	if _any([8]):
		await _refuel()
	if _any([9, 10, 11, 12]):
		await _fight()


## The lead put in the air `agl` m above the ground here (or at the world point `at`) at `speed` m/s heading north,
## the flight in its slots.
func _in_air(agl: float, speed: float, at := Vector3.INF) -> void:
	var heading := 0.0
	var w: Vector3 = tv.player_world() if at == Vector3.INF else at
	var pos: Vector3 = tv.world_to_scene(Vector3(w.x, w.y, _ground(w) + agl))
	tv.frozen = false
	tv.fm_stopped = false
	tv.rig.position = pos
	var vel := Vector3(speed, 0, 0)
	tv.flight.start(settings().own_dir(), tv.player.fm_section, pos, Vector3(0, 0, heading), vel, airborne_flags())
	tv.gear_down = false
	tv.flaps = 0.0
	tv.brakes = false
	tv.throttle = 0.6
	tv._throttle_event()
	await _let_go()
	await frames(2)
	tv.set_ap_switch(0, 1)  # PITCH: ALT HOLD
	tv.set_ap_switch(1, 1)  # ROLL: HDG SEL
	await frames(2)
	tv.flight.set_ap_panel(false, false, false, 0.0, -1.0)
	await ground_streamed(tv, 30000, 10)  # the lead's entity and the ground there first: the wingmen join it
	check(tv.ai.flight_in_air(0.0), "the flight in the air")
	for e in _jets():
		e.shield = true


func _jets() -> Array:
	return tv.ai._ai_members.map(func(mm): return mm[1])


## The camera ship: `off` (forward, right, up m) from the jet `e` in the lead's heading frame.
func _ship(e: Dictionary, off: Vector3, fov: float) -> Array:
	var at: Vector3 = tv.runtime._world_of(e)
	var fr: Array = _flat(float(tv.flight.state().heading))
	var eye: Vector3 = at + fr[0] * off.x + fr[1] * off.y + Vector3(0, 0, off.z)
	return [eye, at, fov]


## The radio menu (sim_flight.gd) path by number (_close_up_shot.gd `_menu`).
func _menu(path: Array) -> bool:
	tv.addon.set_open(true)
	for idn in ["m:wingmen"] + path:
		if not idn in tv.addon.shown and "m:more" in tv.addon.shown:
			tv.addon.choose(tv.addon.shown.find("m:more") + 1)
		var i: int = tv.addon.shown.find(idn)
		if i < 0:
			tv.addon.set_open(false)
			return false
		tv.addon.choose(i + 1)
	return true


## Shot 8: the Re'em 6 km ahead, the request, the door, the jet held on its station (_refuel_shot.gd), the boom seen
## from the cockpit until it is latched.
func _refuel() -> void:
	var me: Vector3 = tv.player_world()
	var h := float(tv.flight.state().heading)
	var fr: Array = _flat(h)
	_tk = load("res://shared/ai/tanker.gd").place(tv, "reem", Vector3(me.x, me.y, 0) + fr[0] * 6000.0, h)
	if _tk == null:
		check(false, "the Re'em placed")
		return
	await fly(tv, 2.0)
	tv.flight.set_fuel(float(tv.flight.state().internal_fuel_kg) * 0.3)
	tv.addon.set_open(true)
	tv.addon.choose(tv.addon.shown.find("m:tanker") + 1)
	tv.addon.choose(1)
	tv.addon.set_open(false)
	tv._command([296, 1, 0])  # the door open
	_rc = tv.receptacle()
	tv.fm_stopped = true
	_tk.test_player_state = _held
	_view(true)
	tv.views.set_head(Vector2(deg_to_rad(HEAD_BOOM.x), deg_to_rad(HEAD_BOOM.y)))
	await ground_streamed(tv, 30000, 10)
	var after := [-1]
	var each := func(i: int):
		if after[0] < 0 and _tk.in_contact():
			after[0] = i
			if _stills != "":
				RenderingServer.frame_post_draw.connect(_still.bind(8), CONNECT_ONE_SHOT)
		return after[0] >= 0 and i - after[0] > int(2.5 * FPS)
	await _film(8, Callable(), each, -1.0, 1 << 30)
	check(_tk.in_contact(), "on the boom (%s)" % [_tk.said])
	_tk.test_player_state = null
	tv.runtime.entities.erase(_tk.ent.key)
	_tk.queue_free()
	tv.tanker = null
	_tk = null
	_view(false)


func _held(dt: float) -> Dictionary:
	var st: Dictionary = _tk.tk.station(_tk._player_id())
	var p: Dictionary = _tk.tk.pose()
	var fwd: Vector3 = Vector3(p.forward.x, 0.0, p.forward.z).normalized()
	var right: Vector3 = fwd.cross(Vector3.UP)
	var at: Vector3 = st.get("at", p.position) + p.velocity * dt
	var centre: Vector3 = at
	if String(st.get("kind", "")) == "receptacle":
		centre = at - fwd * _rc.x - right * _rc.y - Vector3.UP * _rc.z
	tv.rig.position = centre
	tv.rig.basis = Basis(right, Vector3.UP, -fwd)
	return {"position": centre, "velocity": p.velocity, "forward": fwd, "right": right, "up": Vector3.UP}


## Shots 9 to 12: a MiG-29A put ahead of the Sufa for each shot (its first seconds straight: the AI jet starts level
## on the jet's heading): the lock and the Python 5, the break with flares, the gun.
func _fight() -> void:
	await _in_air(2500.0, 230.0)
	await fly(tv, 3.0)
	var w = tv.weapons
	_tap(KEY_A, true)  # Shift + A, the master arm
	w.safety_off = true
	for i in 8:
		if w.stores.current_name() == "PYTH-5":
			break
		_tap(KEY_BRACKETRIGHT)
		await frames(2)
	_tap(KEY_Q)  # the radar on
	await fly(tv, 2.0)
	# 9: the cockpit, a MiG 1.1 km ahead: bugged and locked during the shot.
	var mig := _mig_ahead(500.0, 12.0)
	if mig.is_empty():
		check(false, "a MiG-29A ahead")
		return
	_view(true)
	tv.views.set_head(Vector2.ZERO)
	var lock := func(i: int):
		if i == 20:
			_tap(KEY_ENTER)
		if i == 40 and not w.radar.has_lock():
			_tap(KEY_SLASH)
		if i == 60 and not w.radar.has_lock():
			w.radar.lock_key(String(mig.key))
		return false
	await _film(9, Callable(), lock)
	print("lock: %s" % w.radar.locked().get("key", "none"))
	_tap(KEY_M, true)  # Shift + M: uncage
	await fly(tv, 0.3)
	# 10: the launch, the camera trailing the missile.
	var before: int = w.missiles.size()
	_key(KEY_SPACE, true)
	var gone := await _until(func(): return w.missiles.size() > before, 2.0)
	_key(KEY_SPACE, false)
	check(gone, "the Python 5 away")
	if gone:
		var mis = w.missiles.back()
		var trail := func() -> Array:
			var now: float = w.now
			var mp: Vector3 = mis.last_pos if mis.ended else mis.position(now)
			var mv: Vector3 = mis.velocity(now) if not mis.ended else Vector3(0, 1, 0)
			var d: Vector3 = mv.normalized() if mv.length() > 1.0 else Vector3(0, 1, 0)
			var side := Vector3(d.y, -d.x, 0).normalized()
			return [mp - d * 14.0 + side * 3.0 + Vector3(0, 0, 2.5), mp + d * 120.0, 40.0]
		_view(false)
		await _film(10, trail)
	print("the MiG: state %d" % int(mig.state))
	# 11: a hard break right with flares, from beside the left wingtip, the camera riding the jet.
	_view(false)
	var brk := func(i: int):
		tv.scripted_stick = Vector2(0.9, 0.0) if i < 18 else Vector2(0.1, 0.9)
		if i % 6 == 0 and i > 6:
			w.dispense(w.Stores.FLARE)
		return false
	var tip := func() -> Array:  # behind the left wing, the horizon level
		var xf: Transform3D = tv.rig.global_transform
		var eye: Vector3 = xf.origin + xf.basis * Vector3(-14.0, 3.0, 26.0)
		var b := Basis.looking_at(xf * Vector3(0.0, 0.0, -30.0) - eye, Vector3.UP)
		return [Transform3D(b, eye), 50.0]
	tv.throttle = 1.0
	tv._throttle_event()
	await _film(11, tip, brk)
	await _let_go()
	# 12: a second MiG in the gun sight 300 m ahead, a burst.
	await _in_air(2500.0, 230.0)
	_tap(KEY_Q)  # dogfight
	await fly(tv, 1.0)
	mig = _mig_ahead(260.0, 8.0)
	_view(true)
	tv.views.set_head(Vector2.ZERO)
	var burst := func(i: int):
		if i == 15:
			w.gun_trigger()
		if i == 60:
			w.gun_stop()
		return false
	await _film(12, Callable(), burst)
	w.gun_stop()
	_view(false)


## A MiG-29A `dist` m ahead of the player's jet and `up` m above, on its heading at its speed; its entity.
func _mig_ahead(dist: float, up: float) -> Dictionary:
	var me: Vector3 = tv.player_world()
	var st: Dictionary = tv.flight.state()
	var h := float(st.heading)
	var fr: Array = _flat(h)
	var at: Vector3 = me + fr[0] * dist + Vector3(0, 0, up)
	var spd: float = Vector3(st.velocity).length()
	var route := [[at.x + fr[0].x * 60000.0, at.y + fr[0].y * 60000.0, at.z, 0]]
	var e: Dictionary = tv.ai.spawn("mig29a", at, h, route, -1, {}, spd)
	return e


## Shot 13: the four-ship low over the desert, the camera on the ground under its track looking up as it passes.
func _low_pass() -> void:
	var lead: Dictionary = tv.runtime.player_entity()
	var me: Vector3 = tv.player_world()
	print(
		(
			"low pass: %.0f m above the ground, the jets %s m off"
			% [me.z - _ground(me), _jets().map(func(e): return roundi((tv.runtime._world_of(e) - me).length()))]
		)
	)
	var fr: Array = _flat(float(tv.flight.state().heading))
	var v: float = Vector3(tv.flight.state().velocity).length()
	var cam: Vector3 = me + fr[0] * (v * 4.0) + fr[1] * 40.0
	cam.z = _ground(cam) + 1.8
	var look := func() -> Array:
		var j: Vector3 = tv.runtime._world_of(lead)
		return [cam, j + Vector3(0, 0, -10.0), 30.0]
	await _film(13, look)


# --- The Adir at night ---------------------------------------------------------------------------------------------


## Shot 16: the Adir over Beersheba at night, the chase camera behind and below its wing, the town's lights beneath.
func _night() -> void:
	var s := settings()
	var fc := {"flight": 2, "area": "Hatzerim", "home": "Nevatim", "seed": 7, "start": "air"}
	var id := sim_mission("nevatim_free")
	_fly.prepare_free(id, fc)
	s.free_combat = fc
	await _start(id)
	_hour(NIGHT)
	var pos: Vector3 = tv.world_to_scene(NIGHT_AT)
	tv.rig.position = pos
	tv.flight.start(s.own_dir(), tv.player.fm_section, pos, Vector3.ZERO, Vector3(200.0, 0, 0), airborne_flags())
	tv.gear_down = false
	tv.throttle = 0.7
	tv._throttle_event()
	tv._command([292, 0, 1])
	tv._command([292, 0, 1])
	tv._command([292, 1, 1])
	await ground_streamed(tv, 30000, 20)
	await fly(tv, 8.0)  # the towns' lights made
	var t := [0.0]
	var orbit := func() -> Array:
		t[0] += 1.0 / FPS
		var j: Vector3 = tv.player_world()
		var fr: Array = _flat(float(tv.flight.state().heading))
		var a: float = 0.5 + t[0] * 0.05
		return [j - fr[0] * 24.0 * cos(a) + fr[1] * 24.0 * sin(a) + Vector3(0, 0, -2.5), j + Vector3(0, 0, 3.0), 42.0]
	await _film(16, orbit)
