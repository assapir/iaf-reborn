# Dev helper (not run by tools/test.sh): the shots of Modern IAF's start-up short (a vertical phone film, 1080 x 1920)
# from a scripted camera director, for Godot's movie writer: the F-16I Sufa's cold start at Ramon at dawn by the
# start-up card's steps and keys (modern-iaf/docs/training.md §7.1), the tower's calls (§8), the taxi, the line-up and
# the afterburner take-off. The director is _promo_movie.gd's, extended: each shot prints "SEG <n> <first frame>
# <last frame>", each key moment "EV <kind> <frame>"; between shots the picture is black. The speech bus is muted:
# each sound the game starts prints "PLAY <name> <frame>" and each radio line "SAID <template> <frame> <files>"; the
# cut lays the calls in from the game's voice files. The shots:
#   1 the Sufa parked in its shelter, canopy up, long lens, dawn; 2 the dark cockpit, the head panning down;
#   3 MAIN PWR to MAIN (Ctrl+B); 4 the cockpit lit on the battery; 5 the JFS to START 2 (Ctrl+J); 6 the RPM gauge as
#   the JFS cranks; 7 the throttle out of OFF to idle at 20 % (the 1 key, the pilot's hand on it); 8 the light-off,
#   low ahead of the intake; 9 the engine gauges climbing; 10 the displays coming on with the generators; 11 the
#   AVIONIC POWER switches (Ctrl+A); 12 the HUD alive; 13 the canopy closing (Ctrl+K); 14 the taxi out; 15 over the
#   nose on the taxiway; 16 lined up, long lens up the runway; 17 the view down the runway over the HUD as the burner
#   lights; 18 the burner from behind; 19 the roll and the lift-off from a camera car; 20 the climb-out (the title).
# The tower calls are made between shots: start-up, taxi, line-up, take-off.
# PROMO_SHOTS=1,2,... films those shots only; the start-up's steps run inside shots 3, 5, 7, 11 and 13 and the roll
# inside 17 to 20, so those are always in the list. PROMO_STILLS=<dir> also saves three frames of each shot. The
# movie writer's frame size is the project's viewport size, so a take sets it for the run in an override.cfg
# (git-ignored) and removes it after. A real render, one at a time:
#   printf '[display]\nwindow/size/viewport_width=1080\nwindow/size/viewport_height=1920\n' >modern-iaf/override.cfg
#   flock ~/.cache/iaf-gpu-bench.lock tools/godot_window.sh IAF_DEFAULT_SETTINGS=1 -- --log-file <temp> \
#     --resolution 1080x1920 --path modern-iaf --write-movie <out.avi> --fixed-fps 30 \
#     -s ../modern-iaf/tests/_startup_movie.gd
#   rm modern-iaf/override.cfg
extends "res://tests/_promo_movie.gd"

## The hour: the sun a few degrees up in the east, the jet lit gold.
const START_HOUR := 6.45
## The taxi (test_mvp.gd's): speed (m/s), slower within TURN_M of a turn; a point passed within REACH_M; the jet steers
## to a point LOOK_M ahead on the leg.
const TAXI_MS := 8.0
const TURN_MS := 2.5
const TURN_M := 70.0
const REACH_M := 6.0
const LOOK_M := 12.0
## The clock in the black between shots (the taxi to the holding point).
const FAST := 4.0
## The rotation (kt) and the pitch held after it (deg).
const ROTATE_KT := 155.0
const CLIMB_PITCH := 12.0

var _played := 0
var _said := 0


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
	s.ignore_close = true  # a close request mid-take (from the desktop) would quit the take
	# The picture rendered at the film's 1080 x 1920 whatever size the desktop gives the window (a window taller than
	# the screen is maximized to a landscape one): the movie writer takes the root viewport's frames.
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
	root.content_scale_size = Vector2i(1080, 1920)
	var top := CanvasLayer.new()
	top.layer = 128
	root.add_child(top)
	_black = ColorRect.new()
	_black.color = Color.BLACK
	_black.set_anchors_preset(Control.PRESET_FULL_RECT)
	top.add_child(_black)
	RenderingServer.frame_pre_draw.connect(_pre_draw)
	RenderingServer.frame_pre_draw.connect(_log_sounds)
	AudioServer.set_bus_mute(AudioServer.get_bus_index("IafSpeech"), true)
	await _startup()
	RenderingServer.frame_pre_draw.disconnect(_pre_draw)
	RenderingServer.frame_pre_draw.disconnect(_log_sounds)
	Engine.time_scale = 1.0
	if is_instance_valid(tv):
		tv.queue_free()
	await frames(3)


## Every sound the game starts and every radio line, with the frame (the cut's sync and its calls).
func _log_sounds() -> void:
	if not is_instance_valid(tv) or tv.get("sounds") == null:
		return
	var pl: Array = tv.sounds.played
	for i in range(_played, pl.size()):
		print("PLAY %s %d" % [pl[i], Engine.get_process_frames()])
	_played = pl.size()
	var said: Array = tv.radio.said
	for i in range(_said, said.size()):
		print("SAID %s %d %s" % [said[i].template, Engine.get_process_frames(), ",".join(said[i].wavs)])
	_said = said.size()


# --- The start-up ---------------------------------------------------------------------------------------------------


func _startup() -> void:
	var id := sim_mission("ramon_takeoff")
	_fly.prepare(id)
	await _start(id)
	_played = tv.sounds.played.size()
	_hour(START_HOUR)
	await ground_streamed(tv, 30000, 20)
	await fly(tv, 2.0)
	var w: Vector3 = _me()
	var fr: Array = _flat(float(tv.flight.state().heading))
	var fwd: Vector3 = fr[0]
	var right: Vector3 = fr[1]
	var up := Vector3(0, 0, 1)
	# 1: the parked jet from its front quarter, a long lens pushing in.
	var t := [0.0]
	var front := func() -> Array:
		t[0] += 1.0 / FPS
		return [w + fwd * 46.0 - right * 7.0 + up * 1.5, w + fwd * 2.0 + up * 2.0, 26.0 * (1.0 - 0.025 * t[0])]
	await _film(1, front, Callable(), 4.0)
	# 2: the dark cockpit, the head panning from the canopy's bow down to the panel.
	_view(true)
	_no_hud = true
	tv.cockpit.helmet_power = false
	var pan := func(i: int):
		var k := smoothstep(0.0, 1.0, i / (3.0 * FPS))
		tv.views.snap = Vector2(deg_to_rad(lerpf(-28.0, -6.0, k)), deg_to_rad(lerpf(8.0, -16.0, k)))
		return false
	await _film(2, Callable(), pan, 3.0)
	# 3: MAIN PWR to MAIN: the lamps and the engine gauges live.
	_body(false)
	await _close("MAIN_PWR", 16.0)
	await _film(3, Callable(), _at(18, _press_ev.bind(KEY_B, "battery")), 3.0)
	# The start-up call (the tower's clearance), then 4: the cockpit lit on the battery, the head drifting.
	_lens(0.0)
	_body(true)
	tv.views.snap = Vector2(deg_to_rad(-10.0), deg_to_rad(-14.0))
	await _call("startup")
	var drift := func(i: int):
		tv.views.snap = Vector2(deg_to_rad(-10.0 + i * 0.05), deg_to_rad(-14.0))
		return false
	await _film(4, Callable(), drift, 4.0)
	# 5: the JFS to START 2: it cranks the engine.
	_body(false)
	await _close("JFS", 16.0)
	await _film(5, Callable(), _at(18, _press_ev.bind(KEY_J, "jfs")), 3.0)
	# 6: the RPM gauge as the JFS cranks it toward 20 %.
	await _close("anim169", 10.0)
	await _film(6, Callable(), Callable(), 4.0)
	await _until(func(): return float(tv.flight.state().rpm) >= 0.2, 30.0)
	# 7: the throttle out of OFF to idle (the pilot's hand on it): the fuel on.
	_body(true)
	await _close("THROTTLE", 50.0, Vector2(0.0, 0.1))
	await _film(7, Callable(), _at(18, _idle_ev), 3.0)
	# 8: the light-off, low ahead of the intake.
	_view(false)
	var tail := func() -> Array: return [w + fwd * 24.0 - right * 3.0 + up * 0.9, w + fwd * 3.0 + up * 1.3, 30.0]
	var lit := [false]
	var light := func(_i: int):
		if not lit[0] and String(tv.flight.state().get("start_phase", "")) == "accel":
			lit[0] = true
			_ev("lightoff")
		return false
	await _film(8, tail, light, 6.0)
	# 9: the engine gauges climbing to idle.
	_view(true)
	_body(false)
	await _close("anim169", 16.0)
	await _film(9, Callable(), Callable(), 3.0)
	# 10: the displays coming on with the generators.
	_lens(0.0)
	_body(true)
	tv.views.snap = Vector2(0.0, deg_to_rad(-20.0))
	await _until(func(): return float(tv.flight.state().rpm) >= 0.5, 40.0)  # the displays 3 s after 52 %
	var on := [false]
	var displays := func(_i: int):
		if not on[0] and tv.cockpit.power >= 2:
			on[0] = true
			_ev("displays")
		return false
	await _film(10, Callable(), displays, 5.0)
	await _until(func(): return String(tv.flight.state().get("start_phase", "")) == "running", 30.0)
	# 11: the AVIONIC POWER switches on.
	_body(false)
	await _close("AVIONICS_MMC", 16.0)
	await _film(11, Callable(), _at(12, _press_ev.bind(KEY_A, "avionics")), 2.5)
	_ctrl(KEY_N)  # the INS to STOR HDG: aligned in the taxi
	# 12: the HUD alive.
	_lens(0.0)
	_body(true)
	_no_hud = false
	tv.cockpit.helmet_power = true
	tv.views.snap = null
	_hud_lens()
	await frames(10)
	await _film(12, Callable(), _swayed, 3.0)
	tv.cockpit.zoom = tv.cockpit.ZOOM_MIN
	tv.views.snap = null
	# 13: the canopy closing and locking, from beside the cockpit.
	_view(false)
	var side := func() -> Array: return [w + fwd * 13.0 - right * 2.5 + up * 3.6, w + fwd * 4.0 + up * 2.0, 34.0]
	await _film(13, side, _at(8, _press_ev.bind(KEY_K, "canopy")), 5.0)
	await fly(tv, 11.0)  # the canopy down (10 s) and locked
	# The taxi call, then 14: the taxi out, from the ground beside the first leg.
	await _call("taxi")
	var ibx: Dictionary = settings().load_ibx(settings().own_dir().path_join("iaf.ibx"))["Ramon"]
	var path: Array = []
	for i in int(ibx.TaxiWayPtsFrom):
		path.append(Vector2(float(ibx["FromTaxiPtX%d" % i]), float(ibx["FromTaxiPtY%d" % i])))
	var hdg := float(ibx.RunwayNumber)
	tv.brakes = false
	tv.flight.set_switch("parking_brake", 0)
	tv.scripted_stick = Vector2.ZERO
	var taxi := _taxi(path.slice(0, -1))
	var out_eye: Vector3 = w + fwd * 55.0 + right * 14.0 + up * 1.4
	var out := func() -> Array: return [out_eye, _me() + up * 1.8, 18.0]
	await _film(14, out, _stepping.bind(taxi, "taxi"), 5.0)
	# 15: over the nose on the taxiway.
	_view(true)
	_no_hud = true
	tv.views.snap = Vector2(0.0, deg_to_rad(-4.0))
	await _film(15, Callable(), _stepping.bind(taxi, ""), 3.0)
	tv.views.snap = null
	# The rest of the way in the black on a fast clock; the line-up call at the holding point, the INS to NAV.
	_view(false)
	Engine.time_scale = FAST
	while not taxi.done:
		taxi.step()
		await process_frame
	Engine.time_scale = 1.0
	_ctrl(KEY_N)
	_ctrl(KEY_N)
	await _call("lineup")
	var lu := _taxi([path[-1]], hdg)
	Engine.time_scale = FAST
	while not lu.done:
		lu.step()
		await process_frame
	Engine.time_scale = 1.0
	await fly(tv, 2.0)
	# The take-off call, then 16: lined up, from far up the runway.
	await _call("takeoff")
	var j0: Vector3 = _me()
	var rf: Array = _flat(float(tv.flight.state().heading))
	print("lined up: heading %.1f, runway %.1f" % [float(tv.flight.state().heading), hdg])
	var rdir: Vector3 = rf[0]
	var rside: Vector3 = rf[1]
	var ahead := func() -> Array:
		var eye: Vector3 = j0 + rdir * 260.0 + rside * 4.0
		eye.z = _gnd(eye) + 1.4
		return [eye, j0 + up * 1.8, 6.5]
	await _film(16, ahead, Callable(), 6.0)
	# 17: the view down the runway over the HUD as the burner lights and the roll starts.
	_view(true)
	_no_hud = false
	tv.views.snap = Vector2(0.0, deg_to_rad(-3.0))
	var roll := _Roll.new(self, j0, rdir, float(tv.flight.state().heading))
	var go := func(i: int):
		if i == 60:
			tv.throttle = 1.0
			tv._throttle_event()
			tv.brakes = false
			tv.flight.set_switch("parking_brake", 0)
			_ev("ab")
		if i >= 60:
			roll.step()
		return false
	await _film(17, Callable(), go, 4.5)
	tv.views.snap = null
	# 18: the burner from behind as the jet rolls away.
	_view(false)
	var behind := func() -> Array:
		var eye: Vector3 = j0 - rdir * 45.0 + rside * 7.0
		eye.z = _gnd(eye) + 1.1
		return [eye, _me() + up * 1.5, 12.0]
	await _film(18, behind, _stepping.bind(roll, ""), 3.0)
	# 19: the roll and the lift-off from a camera car ahead of the jet on its right, to 2.5 s after the lift-off.
	var car := func() -> Array:
		var j: Vector3 = _me()
		var eye: Vector3 = j + rdir * 55.0 + rside * 38.0
		eye.z = _gnd(eye) + 1.2
		return [eye, j + up * 1.6, 14.0]
	var lifted := [-1]
	var lift := func(i: int):
		roll.step()
		if lifted[0] < 0 and not bool(tv.flight.state().get("on_ground", true)):
			lifted[0] = i
			_ev("wheels_up")
		return lifted[0] >= 0 and i - lifted[0] > int(2.5 * FPS)
	await _film(19, car, lift, 30.0)
	# 20: the climb-out from beside the runway, the lens narrowing to keep the jet's size (the cut's title over it).
	var spot: Vector3 = _me() - rdir * 120.0 + rside * 45.0
	spot.z = _gnd(spot) + 1.5
	var away := func() -> Array:
		var j: Vector3 = _me()
		return [spot, j, clampf(rad_to_deg(2.0 * atan(14.0 / maxf(spot.distance_to(j), 1.0))), 2.0, 40.0)]
	await _film(20, away, _stepping.bind(roll, "title"), 6.0)
	await _let_go()


## Ctrl+`k` (the start-up card's step) and the event `kind`.
func _press_ev(k: Key, kind: String) -> void:
	_ctrl(k)
	_ev(kind)


## The throttle out of OFF to idle (the 1 key: the card's idle step).
func _idle_ev() -> void:
	_tap(KEY_1)
	_ev("throttle")


func _swayed(i: int) -> bool:
	_sway(i)
	return false


## _film's `each` for a moving jet: `mover` (a _Taxi or _Roll) stepped; the event `kind` (if any) at the shot's first
## frame (the title: 15 frames in).
func _stepping(i: int, mover: Object, kind: String) -> bool:
	if kind != "" and i == (15 if kind == "title" else 0):
		_ev(kind)
	mover.step()
	return false


## A callable for _film's `each`: `act` at frame `at` of the shot.
func _at(at: int, act: Callable) -> Callable:
	return func(i: int):
		if i == at:
			act.call()
		return false


func _ctrl(k: Key) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.ctrl_pressed = true
	e.pressed = true
	tv._unhandled_input(e)
	e = e.duplicate()
	e.pressed = false
	tv._unhandled_input(e)


## The pilot's body in the 3D cockpit shown or not (the close-ups of the left console: the arm in front of it).
func _body(on: bool) -> void:
	if tv.cockpit_3d != null:
		tv.cockpit_3d.body_off = not on  # cockpit3d.gd show_body


## The 3D cockpit's lens: `hdeg` degrees across the picture (0: the game's own).
func _lens(hdeg: float) -> void:
	tv.cockpit.focal_3d = 0.0 if hdeg <= 0.0 else tv.cockpit.size.x / 2.0 / tan(deg_to_rad(hdeg) / 2.0)


## The head turned to the 3D cockpit's control `node` (test_mvp.gd _aim), then lifted by `off` (rad), the lens `hdeg`
## across: a close-up from the seat.
func _close(node: String, hdeg: float, off := Vector2.ZERO) -> void:
	var mi: Node3D = tv.cockpit_3d.find_child(node, true, false)
	if mi == null:
		print("no control %s" % node)
		return
	_lens(hdeg)
	var cam: Camera3D = tv.cockpit_3d.camera
	var at := func() -> Vector3:
		var m := mi as MeshInstance3D
		return mi.global_transform * (m.get_aabb().get_center() if m != null else Vector3.ZERO)
	var h := Vector2.ZERO
	for i in 6:
		tv.views.snap = h
		await frames(3)
		var d: Vector3 = cam.global_transform.affine_inverse() * at.call()
		h += Vector2(-atan2(-d.x, -d.z), atan2(d.y, Vector2(d.x, d.z).length()))
	tv.views.snap = h + off
	await frames(3)


## The tower's call `id` by the radio menu (test_mvp.gd _call), its answer and the readback played out.
func _call(id: String) -> void:
	_ctrl(KEY_T)
	_tap(KEY_1)  # Tower
	var i: int = tv.addon.shown.find(id)
	if i < 0:
		print("no call %s in %s" % [id, tv.addon.shown])
		tv.addon.set_open(false)
		return
	_ev("call_" + id)
	_tap(KEY_1 + i)
	await fly(tv, 9.0)


func _taxi(path: Array, hdg := INF) -> _Taxi:
	return _Taxi.new(self, path, hdg)


## The taxi along `path` (world x, y), stepped once a frame (test_mvp.gd _taxi): steering by the nose wheel to a point
## ahead on the leg, slow through the turns; at its end turned onto `hdg` (INF: none) and stopped.
class _Taxi:
	var d
	var path: Array
	var hdg: float
	var i := 0
	var from: Vector2
	var done := false

	func _init(director, p: Array, h: float) -> void:
		d = director
		path = p
		hdg = h
		var w: Vector3 = d.tv.player_world()
		from = Vector2(w.x, w.y)

	func step() -> bool:
		if done:
			return false
		var tv = d.tv
		var w: Vector3 = tv.player_world()
		var at := Vector2(w.x, w.y)
		if i < path.size():
			var dist := at.distance_to(path[i])
			if dist < REACH_M or (i == path.size() - 1 and dist < 25.0):
				from = path[i]
				i += 1
				return false
			var turn := dist < TURN_M and i + 1 < path.size()
			var leg: Vector2 = path[i] - from
			var along := clampf((at - from).dot(leg.normalized()), 0.0, leg.length())
			var aim: Vector2 = from + leg.normalized() * minf(along + LOOK_M, leg.length())
			var err := _err(tv, aim)
			var last := i == path.size() - 1 and dist < TURN_M
			_drive(tv, err, TURN_MS if turn or absf(err) > 15.0 or last else TAXI_MS)
			return false
		if hdg != INF and absf(wrapf(hdg - float(tv.flight.state().heading), -180.0, 180.0)) > 3.0:
			var c: Vector2 = path[-1]
			_drive(tv, _err(tv, c + Vector2(sin(deg_to_rad(hdg)), cos(deg_to_rad(hdg))) * 150.0), TURN_MS)
			return false
		tv.throttle = 0.0
		tv._throttle_event()
		tv.brakes = true
		done = float(tv.flight.state().speed) < 0.5
		return false

	static func _err(tv, p: Vector2) -> float:
		var w: Vector3 = tv.player_world()
		return wrapf(rad_to_deg(atan2(p.x - w.x, p.y - w.y)) - float(tv.flight.state().heading), -180.0, 180.0)

	static func _drive(tv, err: float, target_ms: float) -> void:
		tv.scripted_rudder = clampf(err / 25.0, -1.0, 1.0)
		var v: float = tv.flight.state().speed
		tv.throttle = clampf((target_ms - v) * 0.08, 0.0, 0.6)
		tv._throttle_event()
		tv.brakes = v > target_ms + 0.5


## The take-off roll on the centreline (test_mvp.gd _roll): the rudder on a point 300 m ahead on the runway's line, the
## pull at ROTATE_KT to CLIMB_PITCH, the wings level on the heading, the gear up 2 s after the lift-off.
class _Roll:
	var d
	var line0: Vector2
	var dir: Vector2
	var hdg: float
	var gear_at := INF

	func _init(director, j0: Vector3, rdir: Vector3, h: float) -> void:
		d = director
		var w: Vector3 = d.tv.scene_to_world(d._sc(j0))
		line0 = Vector2(w.x, w.y)
		dir = Vector2(rdir.x, rdir.y)
		hdg = h

	func step() -> void:
		var tv = d.tv
		var st: Dictionary = tv.flight.state()
		var w: Vector3 = tv.player_world()
		var along := (Vector2(w.x, w.y) - line0).dot(dir)
		if st.on_ground:
			tv.scripted_rudder = clampf(_Taxi._err(tv, line0 + dir * (along + 300.0)) / 10.0, -1.0, 1.0)
			var pull: bool = float(st.speed_kt) > ROTATE_KT and float(st.pitch) < CLIMB_PITCH
			tv.scripted_stick = Vector2(0, 0.6 if pull else 0.0)
			return
		if gear_at == INF:
			gear_at = tv._sim_time + 2.0
		elif tv._sim_time > gear_at and tv.gear_down:
			tv._toggle_gear()
		tv.scripted_rudder = 0.0
		var herr := wrapf(hdg - float(st.heading), -180.0, 180.0)
		var pitch_cmd := clampf((CLIMB_PITCH - float(st.pitch)) * 0.1, -0.3, 0.5)
		var roll_cmd := clampf((clampf(herr * 2.0, -15.0, 15.0) - float(st.roll)) * 0.03, -0.5, 0.5)
		tv.scripted_stick = Vector2(roll_cmd, pitch_cmd)
