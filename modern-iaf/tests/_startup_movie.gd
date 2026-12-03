# Dev helper (not run by tools/test.sh): the shots of Modern IAF's start-up short (a vertical phone film, 1080 x 1920)
# from a scripted camera director, for Godot's movie writer: a jet's whole cold start at its base in the morning
# (STARTUP_JET: f16i, the F-16I Sufa at Ramon, the default; f35i, the F-35I Adir at Nevatim, its IPP start and self
# test), as the training course teaches it (modern-iaf/docs/training.md §7.1, §12; the ground lessons' steps): the
# start-up call to the tower first, then every item of the jet's checklist card from BEFORE STARTING ENGINE through
# BEFORE TAKEOFF in the card's order, each its own short shot (the head turned to its controls, a lens that takes them
# in, the pointer working them as the card says: the game's own click sound with each), the taxi call, the taxi, the
# line-up call, the line-up, the take-off call and the afterburner take-off with a normal rotation (ROTATE_PITCH). An
# item the card reads and does not check is shown by a look at its control (READ), or from outside where its result
# shows (the flight controls, the speed brakes); one with neither is named in the log ("not filmed"). The opening, the
# cover shots over each call (the cut lays the exchange in from the call's moment) and the take-off's shots are its own.
# Each shot prints "SHOT <n> <kind> <what>" and "SEG <n> <first frame> <last frame>", each key moment "EV <kind>
# <frame>"; between shots the picture is black. The speech bus is muted: each sound the game starts prints "PLAY <name>
# <frame>" and each radio line "SAID <template> <frame> <files>"; the cut (the film folder's cut.py) lays the calls in
# from the game's voice files. The settings: Graphics preset "everything" (the log's "graphics:" line says what this
# machine gave). STARTUP_SCALE=1.5 renders the picture at 1620 x 2880 (the cut scales it down: no shimmer; 2 makes an
# AVI over the writer's 4 GB). The movie writer's frame size is the project's viewport size, so a take sets it and the
# shadow map's size for the run in an override.cfg (git-ignored) and removes it after. A real render, one at a time:
#   printf '[display]\n%s\n%s\n[rendering]\n%s\n%s\n' window/size/viewport_width=1620 \
#     window/size/viewport_height=2880 lights_and_shadows/directional_shadow/size=8192 \
#     lights_and_shadows/directional_shadow/soft_shadow_filter_quality=5 >modern-iaf/override.cfg
#   flock ~/.cache/iaf-gpu-bench.lock tools/godot_window.sh IAF_DEFAULT_SETTINGS=1 STARTUP_SCALE=1.5 \
#     STARTUP_JET=f16i -- \
#     --log-file <temp> --resolution 1080x1920 --path modern-iaf --write-movie <out.avi> --fixed-fps 30 \
#     -s ../modern-iaf/tests/_startup_movie.gd
#   rm modern-iaf/override.cfg
extends "res://tests/_promo_movie.gd"

## The jets (STARTUP_JET): the take-off mission, the name in the shots' lines, the rotation speed (kt, test_mvp.gd
## ROTATE_KT), the F-35I's start (the IPP) or the F-16's (the JFS), the head-up display's name and the taxi-out shot's
## camera from the spot (m ahead, right, up: at Nevatim the Sufa's place is inside a wall).
const JETS := {
	"f16i":
	{
		"mission": "ramon_takeoff",
		"name": "the Sufa",
		"rotate_kt": 155.0,
		"f35": false,
		"hud": "the HUD",
		"out": Vector3(55, 14, 1.4)
	},
	"f35i":
	{
		"mission": "nevatim_takeoff",
		"name": "the Adir",
		"rotate_kt": 160.0,
		"f35": true,
		"hud": "the helmet display",
		"out": Vector3(40, -9, 1.4)
	},
}
## The hour: the sun about 20 degrees up, the apron and the shelter's mouth in warm light (6:45 left the cockpit in the
## shelter's shade).
const START_HOUR := 7.75
## The taxi (test_mvp.gd's): speed (m/s), slower within TURN_M of a turn; a point passed within REACH_M; the jet steers
## to a point LOOK_M ahead on the leg.
const TAXI_MS := 8.0
const TURN_MS := 2.5
const TURN_M := 70.0
const REACH_M := 6.0
const LOOK_M := 12.0
## The clock in the black between shots (the line-up).
const FAST := 4.0
## The clock in the black through a wait (the IPP's run-up, the crank, the self test, the canopy, the INS) and the taxi
## to the holding point: the game's time compression (terrain_view.gd _set_time_factor: the flight model in steps of
## a 30th of a second), fewer frames to write.
const WAIT_FAST := 16
## The pitch it raises the nose to on the wheels at ROTATE_RATE deg/s (a normal rotation, held by
## the stick in proportion: no overshoot), the tail strike's pitch (crates/iaf-flight aircraft.rs landing_limits), the
## pitch held in the climb. The rotation's speed is the jet's (JETS); the tail strike's pitch is the airframe's
## (airframe.json tail_strike), else TAIL_STRIKE_DEG (the F-16s').
const ROTATE_PITCH := 11.0
const ROTATE_RATE := 3.0
const TAIL_STRIKE_DEG := 15.0
const CLIMB_PITCH := 12.0
## The F-35I's IPP up to speed this many s after its switch (start.rs IPP starter_s, and a margin).
const IPP_S := 10.5
## The card items read and not worked (no check) shown by a look at their control.
const READ := {
	"oxygen": ["O2", "SW_TEST_OXY"],
	"altimeters": ["ASI_bug-left", "HSI_course-knob"],
	"heading": ["HSI_hdg-knob", "HSI_course-knob"],
	"trim": ["SW_TRIM_DISC_50"],
	"iff": ["ICP_iff"],
	"stores_config": ["SW_STORES_CONFIG"],
	"seat_arm": ["lamp_caution_seat_not_armed_0"],
	"displays": ["HMD_BRT", "MFD_BRT"],
}
## An item's shot: a move every ACT_EVERY frames, the shot held HOLD s after the card ticks it.
const ACT_EVERY := 12
const HOLD := 1.0
## The frames the 3D is drawn under the black before a shot (the exposure and the temporal filters settled).
const WARM := 6
## A close-up's lens: at least LOOK_MIN_DEG across, its controls over LOOK_FILL of the picture's width.
const LOOK_MIN_DEG := 24.0
const LOOK_FILL := 0.6

## The picture rendered at this many times the film's 1080 x 1920 (STARTUP_SCALE; the cut scales it down: every
## pixel of the film the mean of _scale² rendered ones, no shimmer on the fine cockpit and ground textures).
var _scale := maxf(1.0, float(OS.get_environment("STARTUP_SCALE")))
## The shots drawn (STARTUP_SHOTS "first-last"; empty: all).
var _shots: Array = []
var _jet: Dictionary = JETS[OS.get_environment("STARTUP_JET") if OS.get_environment("STARTUP_JET") in JETS else "f16i"]
var _f35: bool = _jet.f35
## The sim time the IPP switch went on: the F-35I's IPP runs up from it, and its 90 s self test (start.rs ready_s)
## counts from it.
var _ipp_t := 0.0
var _played := 0
var _card: Node
var _n := 0  # the shots filmed
var _moves := 0  # an item shot's moves made
var _ticked := -1  # the item shot's frame its item was ticked
var _release := {}  # a held control's release: {node, at (the shot's frame)}
var _said := 0


func run() -> void:
	if DisplayServer.get_name() == "headless":
		check(false, "needs a window")
		return
	await require_data()
	var r := OS.get_environment("STARTUP_SHOTS").split("-", false)
	if r.size() == 2:
		_shots = range(int(r[0]), int(r[1]) + 1)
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
	var keys: Array = p.keys() + ["ground_textures", "model_detail", "ground_roads", "scenery_far", "sky", "water"]
	print("graphics: %s" % ", ".join(keys.map(func(k): return "%s=%s" % [k, s.get(k)])))
	# The picture rendered at the film's 1080 x 1920 whatever size the desktop gives the window (a window taller than
	# the screen is maximized to a landscape one): the movie writer takes the root viewport's frames.
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
	root.content_scale_size = Vector2i(Vector2(1080, 1920) * _scale)
	var top := CanvasLayer.new()
	top.layer = 128
	root.add_child(top)
	_black = ColorRect.new()
	_black.color = Color.BLACK
	_black.set_anchors_preset(Control.PRESET_FULL_RECT)
	top.add_child(_black)
	root.disable_3d = true  # until the first shot (_shot)
	RenderingServer.frame_pre_draw.connect(_pre_draw)
	RenderingServer.frame_pre_draw.connect(_log_sounds)
	RenderingServer.frame_pre_draw.connect(_unlit)
	AudioServer.set_bus_mute(AudioServer.get_bus_index("IafSpeech"), true)
	await _startup()
	RenderingServer.frame_pre_draw.disconnect(_pre_draw)
	RenderingServer.frame_pre_draw.disconnect(_log_sounds)
	RenderingServer.frame_pre_draw.disconnect(_unlit)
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
	var mission: String = _jet.mission
	var base := String(
		JSON.parse_string(FileAccess.get_file_as_string("res://data/missions/%s.json" % mission)).start.base
	)
	var id := sim_mission(mission)
	_fly.prepare(id)
	await _start(id)
	var strike: Dictionary = settings().airframe(tv.player.type).get("tail_strike", {})
	var tail_deg := float(strike.get("deg", TAIL_STRIKE_DEG))
	print("JET %s at %s, rotation %.0f kt, tail strike %.0f deg" % [_jet.name, base, _jet.rotate_kt, tail_deg])
	_played = tv.sounds.played.size()
	_hour(START_HOUR)
	await ground_streamed(tv, 30000, 20)
	await fly(tv, 2.0)
	_card = tv.addon.card
	var w: Vector3 = _me()
	var fr: Array = _flat(float(tv.flight.state().heading))
	var fwd: Vector3 = fr[0]
	var right: Vector3 = fr[1]
	var up := Vector3(0, 0, 1)
	# The opening, the start-up call over it (the lesson's first step: the tower, then the card).
	var t := [0.0]
	var front := func() -> Array:
		t[0] += 1.0 / FPS
		return [w + fwd * 40.0 - right * 9.0 + up * 1.2, w + fwd * 2.0 + up * 1.9, 24.0 * (1.0 - 0.03 * t[0])]
	await _shot(
		"open", "%s in its shelter at %s, canopy up" % [_jet.name, base], front, _at(12, _radio.bind("startup")), 4.0
	)
	var low := func() -> Array:
		return [w + fwd * 12.0 + right * 7.0 + up * 0.8, w + fwd * 1.0 + up * 2.2, 38.0 + _shot_t * 1.5]
	await _shot("open", "the jet's nose from low beside it", low, Callable(), 3.0)
	_view(true)
	_no_hud = true
	tv.cockpit.helmet_power = false
	_lens(0.0)
	var pan := func(i: int):
		var k := smoothstep(0.0, 1.0, i / (3.5 * FPS))
		tv.views.snap = Vector2(deg_to_rad(lerpf(-26.0, -4.0, k)), deg_to_rad(lerpf(6.0, -15.0, k)))
		return false
	await _shot("open", "the dark cockpit, the head panning down to the panel", Callable(), pan, 3.5)
	# The card from its top, item by item, to BEFORE TAKEOFF (training.md §7.1, §12).
	for it: Dictionary in _items(["before_start", "start", "after_start", "before_taxi"]):
		await _item(it, w, fwd, right, up)
	tv.brakes = true  # the parking brake off: held on the toe brakes until the taxi
	# The taxi call, its cover: the jet ready, lights on.
	_view(false)
	var ready := func() -> Array: return [w + fwd * 34.0 + right * 12.0 + up * 1.1, w + fwd * 2.0 + up * 2.0, 28.0]
	await _shot("cover", "ready to taxi, the lights on", ready, _at(10, _radio.bind("taxi")), 4.5)
	var nose := func() -> Array: return [w + fwd * 12.0 + right * 7.0 + up * 0.8, w + fwd * 1.0 + up * 2.2, 40.0]
	await _shot("cover", "the canopy closed, from low by the nose", nose, Callable(), 4.0)
	var other := func() -> Array:
		return [w + fwd * 30.0 - right * 13.0 + up * 1.0, w + fwd * 2.0 + up * 1.8, 30.0 - _shot_t]
	await _shot("cover", "the jet at idle in the shelter's mouth", other, Callable(), 4.5)
	# The taxi out.
	var ibx: Dictionary = settings().load_ibx(settings().own_dir().path_join("iaf.ibx"))[base]
	var path: Array = []
	for i in int(ibx.TaxiWayPtsFrom):
		path.append(Vector2(float(ibx["FromTaxiPtX%d" % i]), float(ibx["FromTaxiPtY%d" % i])))
	var hdg := float(ibx.RunwayNumber)
	tv.brakes = false
	tv.scripted_stick = Vector2.ZERO
	var taxi := _taxi(path.slice(0, -1))
	var oe: Vector3 = _jet.out
	var out_eye: Vector3 = w + fwd * oe.x + right * oe.y + up * oe.z
	var out := func() -> Array: return [out_eye, _me() + up * 1.8, 18.0]
	await _shot("taxi", "the taxi out of the shelter", out, _stepping.bind(taxi, "taxi"), 5.0)
	_view(true)
	_lens(0.0)
	tv.views.snap = Vector2(0.0, deg_to_rad(-4.0))
	await _shot(
		"taxi", "over the nose on the taxiway: brakes and nosewheel steering", Callable(), _stepping.bind(taxi, ""), 3.5
	)
	tv.views.snap = null
	_view(false)
	await _fast(
		func():
			taxi.step()
			return taxi.done,
		900.0
	)
	# BEFORE TAKEOFF at the holding point, then the line-up call.
	for it: Dictionary in _items(["taxi", "before_takeoff"]):
		await _item(it, w, fwd, right, up)
	_view(false)
	var h0: Vector3 = _me()
	var hf: Array = _flat(float(tv.flight.state().heading))
	var hold := func() -> Array:
		var eye: Vector3 = h0 + hf[0] * 70.0 - hf[1] * 18.0
		eye.z = _gnd(eye) + 1.3
		return [eye, h0 + up * 1.8, 14.0]
	await _shot("cover", "at the holding point", hold, _at(10, _radio.bind("lineup")), 4.5)
	await _hud_shot("%s at the holding point" % _jet.hud, 4.0)
	_view(false)
	var hold2 := func() -> Array:
		var eye: Vector3 = h0 - hf[0] * 30.0 + hf[1] * 10.0
		eye.z = _gnd(eye) + 1.6
		return [eye, h0 + up * 1.6, 30.0]
	await _shot("cover", "the burner can from behind, holding", hold2, Callable(), 4.5)
	# The rudder is read only with a scripted stick: the Adir's control check at the hold (`_outside` → `_let_go`)
	# set it to null.
	tv.scripted_stick = Vector2.ZERO
	var lu := _taxi([path[-1]], hdg)
	var onto := func() -> Array:
		var eye: Vector3 = h0 + hf[0] * 60.0 + hf[1] * 25.0
		eye.z = _gnd(eye) + 1.4
		return [eye, _me() + up * 1.8, 26.0]
	await _shot("taxi", "lining up on the runway", onto, _stepping.bind(lu, "lineup"), 4.0)
	Engine.time_scale = FAST
	while not lu.done:
		lu.step()
		await process_frame
	Engine.time_scale = 1.0
	await fly(tv, 1.0)
	# Lined up: the take-off call over the runway.
	var j0: Vector3 = _me()
	var rf: Array = _flat(float(tv.flight.state().heading))
	print("lined up: heading %.1f, runway %.1f" % [float(tv.flight.state().heading), hdg])
	var rdir: Vector3 = rf[0]
	var rside: Vector3 = rf[1]
	var ahead := func() -> Array:
		var eye: Vector3 = j0 + rdir * 260.0 + rside * 4.0
		eye.z = _gnd(eye) + 1.4
		return [eye, j0 + up * 1.8, 6.5]
	await _shot("cover", "lined up, long lens from up the runway", ahead, _at(10, _radio.bind("takeoff")), 5.5)
	await _hud_shot("the runway over %s" % _jet.hud, 4.5)
	_view(false)
	var back := func() -> Array:
		var eye: Vector3 = j0 - rdir * 40.0 + rside * 6.0
		eye.z = _gnd(eye) + 1.1
		return [eye, j0 + up * 1.5, 16.0]
	await _shot("cover", "the jet from behind on the runway", back, Callable(), 4.5)
	# The burner, the roll, a normal rotation (ROTATE_PITCH, no tail contact), the lift-off and the climb.
	_view(true)
	_no_hud = false
	_lens(0.0)
	tv.views.snap = Vector2(0.0, deg_to_rad(-3.0))
	var roll := _Roll.new(self, j0, rdir, float(tv.flight.state().heading))
	var go := func(i: int):
		if i == 30:
			tv.throttle = 1.0
			tv._throttle_event()
			tv.brakes = false
			tv.flight.set_switch("parking_brake", 0)
			_ev("ab")
		if i >= 30:
			roll.step()
		return false
	await _shot("roll", "the throttle to full afterburner, down the runway", Callable(), go, 3.5)
	tv.views.snap = null
	_view(false)
	var behind := func() -> Array:
		var eye: Vector3 = j0 - rdir * 45.0 + rside * 7.0
		eye.z = _gnd(eye) + 1.1
		return [eye, _me() + up * 1.5, 12.0]
	await _shot("roll", "the afterburner from behind as the roll starts", behind, _stepping.bind(roll, ""), 3.0)
	while float(tv.flight.state().speed_kt) < float(_jet.rotate_kt) - 30.0:  # the middle of the roll in the black
		roll.step()
		await process_frame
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
	await _shot("roll", "the rotation and the lift-off from a camera car", car, lift, 30.0)
	var spot: Vector3 = _me() - rdir * 120.0 + rside * 45.0
	spot.z = _gnd(spot) + 1.5
	var away := func() -> Array:
		var j: Vector3 = _me()
		return [spot, j, clampf(rad_to_deg(2.0 * atan(14.0 / maxf(spot.distance_to(j), 1.0))), 2.0, 40.0)]
	await _shot("title", "the climb-out; the title card", away, _stepping.bind(roll, "title"), 6.0)
	print("rotation: most pitch on the ground %.1f deg (tail strike at %.0f)" % [roll.ground_pitch, tail_deg])
	check(roll.ground_pitch < tail_deg - 2.0, "a normal rotation, the tail clear of the runway")
	await _let_go()
	check(true, "the take done")


## `cond` waited for (at most `s` of sim time) on the WAIT_FAST clock.
func _fast(cond: Callable, s: float) -> void:
	tv._set_time_factor(WAIT_FAST)
	await _until(cond, s)
	tv._set_time_factor(1)


## Films the next shot (_film) after its line for the cut: "SHOT <n> <kind> <what>". The 3D drawn only in a drawn shot:
## the black between shots and a shot outside STARTUP_SHOTS ("BLIND <n>": worked in the black, the cut leaves it out)
## cost a frame of 2D only; the 3D comes on WARM frames before its shot (the camera at its place, the picture still
## black). A take of STARTUP_SHOTS quits after its last shot.
func _shot(kind: String, what: String, cam: Callable, each := Callable(), secs := 2.0) -> void:
	_n += 1
	print("SHOT %d %s %s" % [_n, kind, what])
	print("WALL %d %d %d" % [_n, Engine.get_process_frames(), Time.get_ticks_msec()])
	if _shots.is_empty() or _n in _shots:
		_cam_fn = cam
		root.disable_3d = false
		await frames(WARM)
		await _film(_n, cam, each, secs)
	else:
		print("BLIND %d" % _n)
		await _film(_n, cam, _blind.bind(each), secs)
	root.disable_3d = true
	print("WALL %d %d %d" % [_n, Engine.get_process_frames(), Time.get_ticks_msec()])
	if not _shots.is_empty() and _n >= _shots.max():
		print("RESULT %s" % ("FAIL" if failures > 0 else "PASS"))
		await _quit(1 if failures > 0 else 0)


## _film's `each` for a shot left out of the take: the picture kept black, `each` worked.
func _blind(i: int, each: Callable) -> bool:
	_black.visible = true
	return each.call(i) == true if each.is_valid() else false


## The HUD shot (the lens on the glass, the head swaying), the shot's `what` and length.
func _hud_shot(what: String, secs: float) -> void:
	_view(true)
	_body(true)
	_no_hud = false
	tv.cockpit.hud.visible = true
	tv.cockpit.helmet_power = true
	_lens(0.0)
	var drift := func(i: int):
		tv.views.snap = Vector2(deg_to_rad(-0.04 * i), deg_to_rad(-3.0))
		return false
	await frames(6)
	await _shot("hud", what, Callable(), drift, secs)
	tv.views.snap = null


## The card's items of sections `ids`, in its order.
func _items(ids: Array) -> Array:
	return _card.flat.filter(func(it): return String(_card.sections[int(it.section)].id) in ids)


## One card item, its own shot: the head turned to its controls, and the pointer working them as the item's line says
## (_act); an item already as the card wants it, or one read and not worked (no check), a look at its control. The
## start-up's own steps (the JFS or the IPP, the idle or the ENG switch, the canopy, the INS or the self test) and the
## items whose result shows outside have their own shots.
func _item(it: Dictionary, w: Vector3, fwd: Vector3, right: Vector3, up: Vector3) -> void:
	var id := String(it.id)
	var what := String(it.en)
	var c: Dictionary = it.get("check", {})
	if _f35:
		match id:
			"starter":  # the IPP: the panoramic display comes on with its power
				await _look(["IPP"])
				await _shot("item", what, Callable(), _working.bind(it), 3.0)
				# The IPP up to speed in the black; the displays on its power 3 s later (start.rs warmup_s).
				await _fast(func(): return tv._sim_time > _ipp_t + IPP_S, 20.0)
				_body(true)
				_lens(0.0)
				tv.views.snap = Vector2(0.0, deg_to_rad(-20.0))
				var on := [-1.0]
				var lit := func(_i: int):
					if on[0] < 0.0 and tv.cockpit.power >= 2:
						on[0] = _shot_t
						_ev("displays")
					return on[0] >= 0.0 and _shot_t > on[0] + 2.0
				await _shot("ipp", "the panoramic display on the IPP's power", Callable(), lit, 9.0)
				return
			"engine":  # the ENG switch: its guard lifted, then two clicks to NORM (test_mvp.gd _do_item)
				await _look(["ENG"])
				var eng := func(i: int):
					if i in [9, 9 + ACT_EVERY, 9 + 2 * ACT_EVERY]:
						if i == 9 + ACT_EVERY:
							_ev("eng")
						_click("ENG")
					return i > 9 + 2 * ACT_EVERY + int(HOLD * FPS)
				await _shot("item", what, Callable(), eng, 4.0)
				await _lightoff(w, fwd, right, up)
				return
			"selftest":  # the 90 s from the IPP on the fast clock in the black; its end on the panoramic display
				await _fast(func(): return tv._sim_time > _ipp_t + 86.0, 150.0)
				_body(true)
				_lens(0.0)
				tv.views.snap = Vector2(0.0, deg_to_rad(-20.0))
				var on := [-1.0]
				var ready := func(_i: int):
					if on[0] < 0.0 and _card.done.has(id):
						on[0] = _shot_t
						_ev("displays")
					return on[0] >= 0.0 and _shot_t > on[0] + 1.8
				await _shot("item", what, Callable(), ready, 10.0)
				return
	match id:
		"starter":
			await _look(["JFS"])
			await _shot("item", what, Callable(), _working.bind(it), 3.0)
			await _look(["anim169"], 10.0)
			await _shot("jfs", "the RPM as the JFS cranks", Callable(), Callable(), 4.0)
			await _until(func(): return float(tv.flight.state().rpm) >= 0.2, 30.0)
			return
		"engine":
			_body(true)
			await _close("THROTTLE", 50.0, Vector2(0.0, 0.1))
			await _shot("item", what, Callable(), _at(15, _idle_ev), 2.5)
			await _lightoff(w, fwd, right, up)
			return
		"jfs_off":
			await _until(func(): return float(tv.flight.state().rpm) >= 0.46, 40.0)
			await _look(["JFS"])
			await _shot("item", what + " (by itself at 52 % RPM)", Callable(), _held_till.bind(it, 0.8), 8.0)
			return
		"engine_lights":
			_body(true)
			_lens(0.0)
			tv.views.snap = Vector2(0.0, deg_to_rad(-20.0))
			await _until(func(): return float(tv.flight.state().rpm) >= 0.5, 40.0)  # the displays 3 s after 52 %
			var on := [-1.0]
			var displays := func(_i: int):
				if on[0] < 0.0 and tv.cockpit.power >= 2:
					on[0] = _shot_t
					_ev("displays")
				return on[0] >= 0.0 and _shot_t > on[0] + 1.8 and _card.done.has(id)
			await _shot("item", what + "; the displays on", Callable(), displays, 8.0)
			return
		"engine_gauges":
			await _look(["anim169"], 18.0)
			await _shot("item", what, Callable(), Callable(), 2.0)
			return
		"flight_controls", "speedbrakes":
			await _outside(it, up)
			return
		"canopy":
			_view(false)
			var side := func() -> Array:
				return [w + fwd * 13.0 - right * 2.5 + up * 3.6, w + fwd * 4.0 + up * 2.0, 34.0]
			await _shot("canopy", what, side, _at(8, _press_ev.bind(KEY_K, "canopy")), 5.0)
			var t0: float = tv._sim_time
			await _fast(func(): return tv._sim_time > t0 + 11.0, 20.0)  # the canopy down (10 s) and locked
			_view(true)
			return
		"ins":
			# The stored-heading alignment's 90 s in the black, on the fast clock.
			await _fast(func(): return bool(tv.flight.ins_status()[2]), 150.0)
	var ctl: Array = it.get("control", [])
	if ctl.is_empty():
		ctl = READ.get(id, [])
	if ctl.is_empty():
		print("not filmed: %s (read, no control)" % id)
		return
	await _look(ctl)
	if c.is_empty() or _card.done.has(id):
		await _shot("look", what, Callable(), Callable(), 1.2)
	else:
		await _shot("item", what, Callable(), _working.bind(it), 8.0)
	if not c.is_empty() and not _card.done.has(id):
		print("item not ticked: %s" % id)


## The light-off from outside, low ahead of the intake (the jet on its spot `w`): the Adir's IPP cranks to 20 % in the
## black, then the fuel on; the light-off 5 s later, the engine accelerating.
func _lightoff(w: Vector3, fwd: Vector3, right: Vector3, up: Vector3) -> void:
	_view(false)
	var intake := func() -> Array: return [w + fwd * 22.0 - right * 3.0 + up * 0.9, w + fwd * 3.0 + up * 1.3, 32.0]
	var lit := [-1.0]
	var light := func(_i: int):
		if lit[0] < 0.0 and String(tv.flight.state().get("start_phase", "")) == "accel":
			lit[0] = _shot_t
			_ev("lightoff")
		return lit[0] >= 0.0 and _shot_t > lit[0] + 2.5
	if _f35:
		await _fast(func(): return String(tv.flight.state().get("start_phase", "")) == "light-off", 40.0)
	await fly(tv, 1.5)  # the light-off comes 5 s after the fuel on
	await _shot("lightoff", "the light-off, low ahead of the intake", intake, light, 10.0)
	_view(true)


## The flight controls' check from outside, ahead of the jet where it stands (the Sufa's shelter, the Adir's holding
## point) (the stick and the rudder cycled: the
## flaperons, the stabilators and the rudder moving); the speed brakes' at the throttle, its SPD BRK switch (aft open,
## then forward closed).
func _outside(it: Dictionary, up: Vector3) -> void:
	if String(it.id) == "flight_controls":
		var w: Vector3 = _me()
		var fr: Array = _flat(float(tv.flight.state().heading))
		var fwd: Vector3 = fr[0]
		var right: Vector3 = fr[1]
		_view(false)
		var cam := func() -> Array: return [w + fwd * 30.0 + right * 6.0 + up * 2.4, w - fwd * 2.0 + up * 1.5, 30.0]
		var cycle := func(i: int):
			var k := i / FPS
			tv.scripted_stick = Vector2(
				sin(k * PI) if k < 2.0 else 0.0, sin((k - 2.0) * PI) if k >= 2.0 and k < 4.0 else 0.0
			)
			tv.scripted_rudder = sin((k - 4.0) * PI) if k >= 4.0 and k < 6.0 else 0.0
			return false
		await _shot("item", String(it.en), cam, cycle, 6.3)
		await _let_go()  # the controls the pilot's again
		tv.scripted_rudder = null
		_view(true)
		return
	_body(true)
	await _close("THROTTLE", 40.0, Vector2(0.0, 0.1))
	var brakes := func(i: int):
		if i == 10:
			tv._command([206, 1, 0])
		elif i == 70:
			tv._command([206, 0, 0])
			tv._command([206, -1, 0])
		return i > 110 and _card.done.has(it.id)
	await _shot("item", String(it.en), Callable(), brakes, 6.0)


## _film's `each` for an item worked by the pointer: from frame 9, every ACT_EVERY frames the next move it still
## needs (_act); the shot ends HOLD s after the card ticks it.
func _working(i: int, it: Dictionary) -> bool:
	if i == 0:
		_moves = 0
		_ticked = -1
		_release = {}
	if not _release.is_empty() and i >= int(_release.at):
		_mouse(String(_release.node), false)
		_release = {}
	if _card.done.has(it.id):
		if _ticked < 0:
			_ticked = i
		return _release.is_empty() and i - _ticked >= int(HOLD * FPS)
	if i >= 9 and (i - 9) % ACT_EVERY == 0 and _release.is_empty() and _moves < 10:
		_act(it)
		_moves += 1
	return false


## _film's `each` that waits for the card to tick `it` (a switch the jet moves itself), then `hold` s.
func _held_till(i: int, it: Dictionary, hold: float) -> bool:
	if _card.done.has(it.id):
		if _ticked < 0 or i == 0:
			_ticked = i
		return i - _ticked >= int(hold * FPS)
	_ticked = -1
	return false


## The next move item `it` needs (test_mvp.gd _do_item's, by the pointer): a start-up step's switch, a test switch held
## at its test position and let go, a switch clicked on to its place, a lit lamp's reset.
func _act(it: Dictionary) -> void:
	var c: Dictionary = it.check
	var ctl: Array = it.get("control", [])
	match String(c.get("step", "")):
		"main_power", "starter":
			_click(String(ctl[0]))
			if c.step == "starter" and _moves == 0:
				_ev("jfs")
				_ipp_t = tv._sim_time
			return
		"avionics":
			_click(String(ctl[_moves % ctl.size()]))
			return
		"ins":
			_click("INS")
			return
	for n in c.get("test", {}):
		if not _card.seen(n, float(c.test[n])):
			var r: Dictionary = _card.record(n)
			if r.get("mode", "") == "push" or r.has("rest"):
				_mouse(n, true)
				_release = {"node": n, "at": _frame_i() + 14}
			else:
				_click(n)
			return
	for n in c.get("set", {}):
		if not _card.at(n, c.set[n]):
			_click(n)
			return
	if c.has("lamp_off") and not ctl.is_empty():
		_click(String(ctl[0]))
	elif c.has("gear") and not ctl.is_empty():
		_click(String(ctl[0]))


func _frame_i() -> int:
	return int(round(_shot_t * FPS))


## A click (press and release) on control `node`; the game plays the switch's click (cockpit3d_controls.gd put, _send),
## and the director lays one in only where the game played none (a control the click did not move).
func _click(node: String) -> void:
	var n: int = tv.sounds.played.size()
	if _mouse(node, true):
		_mouse(node, false)
	if not tv.sounds.played.slice(n).has("SFX_BUTTON/None"):
		tv.sounds.play("SFX_BUTTON")


## The head turned to the middle of controls `nodes` and the lens to take them all in, about LOOK_FILL of the picture's
## width, at least `hdeg` across (the close-ups never narrower than the cockpit textures stand); the pilot's body off
## (the arms stand in front of the side consoles).
func _look(nodes: Array, hdeg := LOOK_MIN_DEG) -> void:
	var mis: Array = []
	for n in nodes:
		var mi: Node3D = tv.cockpit_3d.find_child(String(n), true, false)
		if mi != null:
			mis.append(mi)
	if mis.is_empty():
		print("no controls %s" % [nodes])
		return
	_view(true)
	_no_hud = true
	_body(false)
	var centre := func() -> Vector3:
		var s := Vector3.ZERO
		for mi: Node3D in mis:
			s += _centre(mi)
		return s / mis.size()
	_lens(hdeg)
	await _aim(centre)
	var cam: Camera3D = tv.cockpit_3d.camera
	var span := 0.0
	for mi: Node3D in mis:
		var d: Vector3 = cam.global_transform.affine_inverse() * _centre(mi)
		span = maxf(span, absf(rad_to_deg(atan2(d.x, -d.z))))
	_lens(clampf(2.0 * span / LOOK_FILL, hdeg, 60.0))
	await frames(3)


static func _centre(mi: Node3D) -> Vector3:
	var m := mi as MeshInstance3D
	return mi.global_transform * (m.get_aabb().get_center() if m != null else Vector3.ZERO)


## The head turned until point `at` (a callable: the head moves the eye) is in the middle of the picture.
func _aim(at: Callable, off := Vector2.ZERO) -> void:
	var cam: Camera3D = tv.cockpit_3d.camera
	var h := Vector2.ZERO
	for i in 6:
		tv.views.snap = h
		await frames(3)
		var d: Vector3 = cam.global_transform.affine_inverse() * at.call()
		h += Vector2(-atan2(-d.x, -d.z), atan2(d.y, Vector2(d.x, d.z).length()))
	tv.views.snap = h + off
	await frames(3)


## The tower's call `id` by the radio menu (test_mvp.gd _call): the pilot's call, the tower's answer and the readback
## queued (the cut lays them in from the PLAY lines after the event).
func _radio(id: String) -> void:
	_ctrl(KEY_T)
	_tap(KEY_1)  # Tower
	var i: int = tv.addon.shown.find(id)
	if i < 0:
		print("no call %s in %s" % [id, tv.addon.shown])
		tv.addon.set_open(false)
		return
	_ev("call_" + id)
	_tap(KEY_1 + i)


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


## A left press (`down`) or its release on the 3D cockpit's control `node` where it shows in the picture, as the
## pointer's (cockpit3d_controls.gd: the switch moves, its command and its click sound); false when it is not there.
func _mouse(node: String, down: bool) -> bool:
	var c3d = tv.cockpit_3d
	var mi: MeshInstance3D = c3d.find_child(node, true, false)
	if mi == null:
		print("no control %s" % node)
		return false
	var e := InputEventMouseButton.new()
	e.position = c3d.camera.unproject_position(mi.global_transform * mi.get_aabb().get_center())
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = down
	c3d.clickable._unhandled_input(e)
	return true


## The pointer's light on the control under it taken off the picture (a film has no pointer).
func _unlit() -> void:
	if is_instance_valid(tv) and tv.cockpit_3d != null and is_instance_valid(tv.cockpit_3d.clickable._hover):
		tv.cockpit_3d.clickable._hover.material_overlay = null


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
	await _aim(func() -> Vector3: return _centre(mi), off)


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
	var rotate_at := INF  # the sim time the rotation began
	var ground_pitch := -INF  # the most pitch on the wheels (deg)
	var _pitch := 0.0
	var _t := INF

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
			var pitch := float(st.pitch)
			var now: float = tv._sim_time
			var rate := (pitch - _pitch) / (now - _t) if now > _t else 0.0
			_pitch = pitch
			_t = now
			ground_pitch = maxf(ground_pitch, pitch)
			if rotate_at == INF and float(st.speed_kt) > float(d._jet.rotate_kt):
				rotate_at = now
			var want := minf(ROTATE_PITCH, (now - rotate_at) * ROTATE_RATE) if rotate_at < INF else 0.0
			var pull := clampf((want - pitch) * 0.12 - rate * 0.08, -0.2, 0.6) if rotate_at < INF else 0.0
			tv.scripted_stick = Vector2(0, pull)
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
