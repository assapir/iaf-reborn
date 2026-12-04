# Dev helper (not run by tools/test.sh): the takes of Modern IAF's two hook shorts (vertical phone films, 1080 x 1920;
# the hooks' rules: frame 0 the most intense moment), from a scripted camera director over the game's own AI and
# weapons (HOOK_FILM):
# - flares: the Sufa low over its weapons range, going away from a Strela-2M team (air_defence.gd spawn, the AI's own
#   drill and launch at the tail, docs/ai.md §15.8); the MAW's warning and the CMDS in SEMI ("Counter" at the launch,
#   modern-iaf/docs/ews.md §4); MAW_REACT s after the launch the pilot breaks toward the missile's side on the
#   scripted stick and consents (Y): the program's flares in the pull; whether the break or a flare beats the missile
#   is the game's own;
# - rwr: the Sufa leading Ramon's four-ship (ramon_four_ship) with a MiG-29A (the dev hook ai_flights.gd spawn and
#   enemy_flight, its own radar and missiles; its bogey the lead by the training fight's `vector`) MIG[0] m behind:
#   its launch, the wingman's real "break" call (crates/iaf-ai flight.rs: the element mate sees the launch), the CMDS
#   in SEMI; the director breaks the jet BREAK_REACT s after the call is heard, toward it (or across the missile's side
#   4 s after the launch without one), and consents: the flares in the pull; after the missile the lift vector on the
#   MiG (the reversal), and the guns defence against its gun pass; a pilot's-eye shot through the canopy when the MiG
#   comes within POV_M. The flight is not shielded: a hit is the game's own.
# The break is the real one (docs/ai.md §8.8 "The player's break", its sources): roll and pull together, the g held,
# military power against an infrared missile; BRK lines log it and "BREAK FIGURES" sums it up.
# Each take is one shot ("SHOT 1 action ..."; the start-up director's _shot) whose camera changes at the moments the
# director sets ("EV cam_<name> <frame>"); the key moments print "EV <kind> <frame>" (launch, counter, consent, flare,
# decoyed, call, break, miss, reverse, overshoot, hit). The speech bus plays in the take and is also recorded alone
# (AudioEffectRecord, HOOK_SPEECH=<wav>, "EV rec <frame>" its first frame): the cut lifts the game's own calls over the
# bed with it.
# HOOK_DRY=1 runs the scenario headless (no camera; the timings and the outcome). The movie writer's frame is the
# project's viewport size: a take sets it in an override.cfg (git-ignored) and removes it after. A real render, one at
# a time:
#   printf '[display]\n%s\n%s\n' window/size/viewport_width=1080 window/size/viewport_height=1920 \
#     >modern-iaf/override.cfg
#   flock ~/.cache/iaf-gpu-bench.lock tools/godot_window.sh IAF_DEFAULT_SETTINGS=1 HOOK_FILM=flares \
#     HOOK_SPEECH=<speech.wav> -- --log-file <temp> --resolution 1080x1920 --path modern-iaf \
#     --write-movie <out.avi> --fixed-fps 30 -s ../modern-iaf/tests/_hook_movie.gd
#   rm modern-iaf/override.cfg
extends "res://tests/_startup_movie.gd"

## The hour of both takes: the sun high enough to light the smoke trails from the side.
const HOOK_HOUR := 8.5
## The flares film: the jet's height over the ground (m) and speed (m/s) as it passes the team (test_manpads.gd's
## Strela case: it launches at the tail), the team this far behind the jet (m) when it comes into sight.
const LOW_AGL_M := 300.0
const LOW_MS := 120.0
const PAST_M := 800.0
## The fight film: the player's height (m above the ground: the wing vapour's humid air, vapour_fx.gd, fades above
## 1,500 m above the sea) and speed (near the F-16A's 330–440 KIAS corner, modern-iaf/docs/flight-model.md §9.11);
## the MiG's start behind the lead (m), to the side, above, and its speed (m/s). HOOK_MIG="behind,side,up,speed"
## overrides it.
const FIGHT_AGL := 1500.0
const FIGHT_MS := 215.0
const MIG := [1500.0, 300.0, 100.0, 300.0]
## The break as real pilots fly it (docs/ai.md §8.8, "The player's break"): roll and pull at once, full stick, to the
## bank that puts the lift vector on the threat, slightly nose low (BREAK_BANK_DEG), or near the ground the level
## turn's bank for the g pulled, at most BREAK_BANK_LOW_DEG (never unload into the deck); the reaction after the call
## or the launch (s); the throttle against an infrared missile (MIL, military: a flare beside a lit afterburner has a
## quarter of its chance, docs/ai.md §15.6), full afterburner once the missile is over.
const BREAK_BANK_DEG := 100.0
const BREAK_BANK_LOW_DEG := 84.0
const BREAK_PULL := 1.0
const BREAK_REACT := 0.3
const MIL := 0.74
## The bank once reached is held with at most this much roll stick.
const HOLD_STICK := 0.35
## Below this height over the ground (m) the break is level (BREAK_BANK_LOW_DEG).
const LOW_BREAK_AGL := 700.0
## The flares film: the pilot's reaction to the MAW's warning (s; the AI's reaction time, docs/ai.md §8.8).
const MAW_REACT := 1.0
## The cut's shot lengths (s): the cockpit through the roll, the close wing and chase shots.
const HUD_S := 1.3
const WING_S := 2.0
## The fight film: the shot beside the MiG at its launch lasts at most this (s), and the break keeps its lift vector on
## the MiG (reversing to its side) within this range (m).
const LAUNCH_S := 1.3
## The wing and chase shots' camera rolls this part of the way with the jet (0: the horizon level, 1: the jet's).
const CAM_ROLL := 0.6
const REVERSE_M := 1500.0
## The MiG crossed this far (m) to the other side of the jet: the reversal (at most one each 2 s).
const REVERSE_SIDE_M := 150.0
## The guns defence: the MiG this close behind (m) in its gun's lead pursuit.
const GUNS_M := 700.0
## The fight film: the throttle while the flight forms up (the jet near its corner speed at the MiG's start), and in a
## dry run (HOOK_DRY: its radio clips play on the real clock, behind the sim's) the break this long after the launch
## in place of the call (a render, its sound on the sim's clock, hears it about 1.4 s after the launch; plus
## BREAK_REACT).
const WAIT_THR := 0.3
const DRY_CALL_S := 1.7
## The fight film's longest take after the MiG is put in the air (sim s).
const HOOK_FIGHT_S := 45.0
## A hit ends the take this long after it (s): the jet's end, then no more.
const HIT_HOLD := 4.5
## The MiG this close (m): the pilot's-eye shot of it through the canopy.
const POV_M := 1300.0
## Its lens across (deg): the MiG at a kilometre still a jet in the picture.
const POV_DEG := 45.0

var _dry := OS.get_environment("HOOK_DRY") == "1"
var _rec: AudioEffectRecord
## The camera the action shot shows now (a name of _cams; "hud", "look" and "pov" the cockpit's), and the break's side
## (-1 left, 1 right) for the wing shot.
var _camname := ""
var _brk_dir := -1.0


func run() -> void:
	if DisplayServer.get_name() == "headless" and not _dry:
		check(false, "needs a window (HOOK_DRY=1: the scenario only)")
		return
	await require_data()
	_fly = load("res://flight/fly.gd")
	var s := settings()
	var p: Dictionary = load("res://shared/util/pref_choices.gd").preset("everything")
	for k in p:
		s.set(k, p[k])
	s.show_info = false
	s.language = "en"
	s.invulnerable = false  # a hit is the game's own: the take ends HIT_HOLD s after it
	s.blackbox = false
	s.ignore_close = true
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
	root.disable_3d = true
	RenderingServer.frame_pre_draw.connect(_pre_draw)
	RenderingServer.frame_pre_draw.connect(_log_sounds)
	_rec = AudioEffectRecord.new()
	AudioServer.add_bus_effect(AudioServer.get_bus_index("IafSpeech"), _rec)
	var film := OS.get_environment("HOOK_FILM")
	if film == "rwr":
		await _rwr_film()
	else:
		await _flares_film()
	_save_speech()
	RenderingServer.frame_pre_draw.disconnect(_pre_draw)
	RenderingServer.frame_pre_draw.disconnect(_log_sounds)
	Engine.time_scale = 1.0
	if is_instance_valid(tv):
		tv.queue_free()
	await frames(3)


## The speech bus's recording from the action shot's first frame, saved to HOOK_SPEECH.
func _rec_start() -> void:
	_rec.set_recording_active(true)
	_ev("rec")


func _save_speech() -> void:
	var out := OS.get_environment("HOOK_SPEECH")
	if not _rec.is_recording_active():
		return
	var wav := _rec.get_recording()
	_rec.set_recording_active(false)
	if out != "" and wav != null:
		wav.save_to_wav(out)
		print("speech saved %s (%.1f s)" % [out, wav.get_length()])


## The camera `name` from here on (its first frame in the log for the cut).
func _cut_to(name: String) -> void:
	if name == _camname:
		return
	_camname = name
	_ev("cam_" + name)
	if name == "hud" or name == "look" or name == "pov":
		# The cockpit: ahead through the HUD, or the head turned to the missile ("look") or the MiG ("pov"), the
		# caller setting the head each frame.
		_view(true)
		_body(true)
		_no_hud = false
		tv.cockpit.hud.visible = true
		_lens(0.0 if name == "hud" else POV_DEG)
		tv.views.snap = Vector2(0.0, deg_to_rad(-2.0))
		_cam_fn = Callable()
	else:
		_view(false)
		_cam_fn = _cams.bind(name)


## The pilot's head turned to the world point `at` (the cockpit's head angles: right and up, rad; the neck's reach
## kept).
func _snap_at(at: Vector3) -> Vector2:
	var o: Dictionary = tv.weapons.own()
	var rel: Vector3 = at - o.pos
	var f: float = rel.dot(o.fwd)
	var r: float = rel.dot(o.right)
	var u: float = rel.dot(o.up)
	var yaw := clampf(atan2(r, f), deg_to_rad(-160.0), deg_to_rad(160.0))
	return Vector2(yaw, clampf(atan2(u, Vector2(f, r).length()), deg_to_rad(-30.0), deg_to_rad(80.0)))


## The jet's own frame: [forward, right, up] (the cameras' frame, world axes).
func _axes() -> Array:
	var st: Dictionary = tv.flight.state()
	var f: Vector3 = st.forward
	var r: Vector3 = st.right
	var u: Vector3 = st.up
	return [_loc(f).normalized(), _loc(r).normalized(), _loc(u).normalized()]


# --- the scenario's state, read by the cameras ----------------------------------------------------------------------
var _team: Dictionary = {}
var _mig: Dictionary = {}
var _m = null  # the missile at the jet
var _m_end := Vector3.INF  # where it ended (cameras' frame)


func _mpos() -> Vector3:
	if _m == null:
		return Vector3.INF
	if _m_end != Vector3.INF:
		return _m_end
	return _locw(_m.last_pos if _m.ended else _m.position(tv.weapons.now))


## The cameras by name: [eye, look, fov] or [eye, look, up, fov] in the cameras' frame. The shots of the jet in its
## break keep to its upper side (its desert camouflage; its grey belly reads as another jet) and roll part
## of the way with it (CAM_ROLL), so the bank shows as the horizon's tilt.
func _cams(name: String) -> Array:
	var j := _me()
	var ax := _axes()
	var f: Vector3 = ax[0]
	var r: Vector3 = ax[1]
	var u: Vector3 = ax[2]
	var flat := Vector3(f.x, f.y, 0.0).normalized()
	var side := Vector3(flat.y, -flat.x, 0.0)
	var tilt := Vector3(0, 0, 1).lerp(u, CAM_ROLL).normalized()
	match name:
		"team":
			# Behind the gunner, looking up at the jet against the sky with the gunner small in the picture's lower part:
			# the launch (the tube's flash and smoke), then the missile climbing after the jet.
			var tp: Vector3 = _locw(tv.runtime._world_of(_team))
			var to: Vector3 = j - tp
			var d := Vector3(to.x, to.y, 0.0).normalized()
			var eye: Vector3 = tp - d * 22.0 + Vector3(d.y, -d.x, 0) * 6.0
			eye.z = _gnd(eye) + 4.0
			var gunner: Vector3 = tp + Vector3(0, 0, 1.4)
			var m := _mpos()
			var tgt := j if m == Vector3.INF else m.lerp(j, 0.3)
			var look: Vector3 = (tgt - eye).normalized() * 0.65 + (gunner - eye).normalized() * 0.35
			return [eye, eye + look * 100.0, 50.0]
		"launch":
			# Beside the MiG's wing and a little behind, looking along its nose toward the jet: the missile off the rail.
			var mp: Vector3 = _pos(_mig)
			var fm: Vector3 = (j - mp).normalized()
			var sm := Vector3(fm.y, -fm.x, 0.0).normalized()
			var eye1: Vector3 = mp - fm * 24.0 + sm * 11.0 + Vector3(0, 0, 4.0)
			var m1 := _mpos()
			var look1: Vector3 = mp + fm * 300.0 if m1 == Vector3.INF else m1.lerp(j, 0.2)
			return [eye1, look1, 40.0]
		"wing":
			# Close over the jet's high wing and a little behind: the bank, the vapour on the wing, the flares.
			var eye2: Vector3 = j - f * 17.0 + u * 6.0 - r * float(_brk_dir) * 7.0
			return [eye2, j + f * 12.0, tilt, 55.0]
		"chase":
			# Behind and above the jet's back: the break in the picture.
			var eye3: Vector3 = j - f * 42.0 + u * 9.0
			return [eye3, j + f * 30.0, tilt, 50.0]
		"far":
			# Far off and below, the jet's end against the sky.
			var e6: Vector3 = _m_end if _m_end != Vector3.INF else j
			return [e6 - flat * 500.0 + side * 700.0 + Vector3(0, 0, -150.0), e6, 30.0]
	return [j - f * 40.0, j, 50.0]


# --- the flares film -------------------------------------------------------------------------------------------------


func _put_low(at: Vector3, agl: float, speed: float) -> void:
	var sp: Vector3 = tv.world_to_scene(Vector3(at.x, at.y, _ground(at) + agl))
	tv.frozen = false
	tv.fm_stopped = false
	tv.rig.position = sp
	tv.flight.start(
		settings().own_dir(), tv.player.fm_section, sp, Vector3.ZERO, Vector3(0, 0, -speed), airborne_flags()
	)
	tv.gear_down = false
	tv.flaps = 0.0
	tv.throttle = 0.74
	tv._throttle_event()
	await _let_go()
	await frames(2)
	tv.set_ap_switch(0, 1)  # PITCH: ALT HOLD
	tv.set_ap_switch(1, 1)  # ROLL: HDG SEL
	await frames(2)
	tv.flight.set_ap_panel(false, false, false, 0.0, -1.0)


## The CMDS to `mode` (Shift + Y from STBY: MAN, SEMI, AUTO), program `prog`; AUTO enabled (Y).
func _cmds(mode: String, prog: int) -> void:
	var e = tv.weapons.ews
	for i in 6:
		if String(e.cmds_state().mode_name) == mode:
			break
		_key(KEY_Y, true, true)
		_key(KEY_Y, false, true)
		await frames(2)
	for i in 4:
		if int(e.cmds_state().program) == prog:
			break
		_ctrl(KEY_Y)
		await frames(2)
	if mode == "AUTO":
		_tap(KEY_Y)
		await frames(2)
	print("CMDS %s" % [e.cmds_state()])


## The missile at the jet followed (st: near, dist, decoyed, end, hit): "end" (the film's) is its own end, or its pass
## once a decoy took it (the distance growing again); it is followed on to its own end either way. "hit" is the
## game's: the jet destroyed (its entity's state 3 or more), whatever the distance.
func _track(st: Dictionary, i: int) -> void:
	var w = tv.weapons
	if not st.counter and tv.sounds.played.slice(int(st.p0)).has("VOC_BBETTY/BTY_COUNTER"):
		st.counter = true
		_ev("counter")
	if not st.flare and w.decoys.size() > 0:
		st.flare = true
		_ev("flare")
	if not st.hit and int(tv.runtime.player_entity().get("state", 0)) >= 3:
		st.hit = true
		st.hit_t = tv._sim_time
		_ev("hit")
	if _m == null or st.gone:
		return
	var mp: Vector3 = _m.last_pos if _m.ended else _m.position(w.now)
	var d: float = mp.distance_to(tv.player_world())
	st.dist = d
	st.near = minf(st.near, d)
	if i % 10 == 0:
		print("MSL %d %.1f s dist %.0f target %s" % [i, tv._sim_time - float(st.launch_t), d, _m.target_key])
	if not st.decoyed and String(_m.target_key).begins_with("decoy:"):
		st.decoyed = true
		_ev("decoyed")
	st.gone = not _m in w.missiles or _m.ended
	var passed: bool = st.decoyed and d > float(st.near) + 150.0
	if int(st.end) < 0 and (st.gone or passed or st.hit):
		_m_end = _locw(mp)
		st.end = i
		st.end_t = tv._sim_time
		if not st.hit:
			_ev("miss")


## The break (st.dir: -1 left, 1 right) on the scripted stick, as real pilots fly it: full roll stick and the full
## pull together from the first frame (the lift vector onto the threat at once; the control system's g onset), the
## roll checked at st.bank by its rate; wings level again when `level`. Logs (BRK, each 5 frames) the time from the
## break, the roll and its rate, the g, the turn rate (the velocity's), the speed, the height and the decoys out.
func _break_stick(st: Dictionary, i: int, level: bool) -> void:
	var fs: Dictionary = tv.flight.state()
	var roll := float(fs.roll)
	var now: float = tv._sim_time
	var dt: float = now - float(st.get("t_prev", now))
	var vel: Vector3 = tv.weapons.own().vel
	var rate := 0.0
	var turn := 0.0
	if dt > 0.0 and float(st.roll) > -999.0:
		rate = wrapf(roll - float(st.roll), -180.0, 180.0) / dt
		turn = rad_to_deg(Vector3(st.v).angle_to(vel)) / dt
	st.roll = roll
	st.t_prev = now
	st.v = vel
	_brk_dir = float(st.dir)
	var bank := float(st.bank)
	if st.get("low", false):  # near the ground the level turn's bank for the g pulled: the lift vector on the horizon
		bank = clampf(rad_to_deg(acos(1.0 / maxf(float(fs.g), 1.2))), 60.0, BREAK_BANK_LOW_DEG)
	var want := 0.0 if level else bank * float(st.dir)
	var err := wrapf(want - roll, -180.0, 180.0)
	# Full stick to the bank, then held with small inputs (HOLD_STICK): a full opposite stick in a slow pull at the α
	# limit (270 kt) rolls the jet through inverted.
	var phase := 0.0 if level else float(st.dir)
	if float(st.get("hold_for", INF)) != phase:
		st.hold_for = phase
		st.held = false
	if absf(err) < 12.0:
		st.held = true
	var x := clampf(err * 0.045 - rate * 0.007, -1.0, 1.0)
	if st.held or level:  # the roll-out eased ("ease your turn": the missile defeated)
		x = clampf(x, -HOLD_STICK, HOLD_STICK)
	tv.scripted_stick = Vector2(x, 0.0 if level else BREAK_PULL)
	if int(st.end) < 0 and not st.get("figures_done", false):  # the first break's figures, against the sources
		st.peak_g = maxf(float(st.get("peak_g", 0.0)), float(fs.g))
		if float(fs.g) >= 8.5 and float(st.get("g85_t", -1.0)) < 0.0:
			st.g85_t = now - float(st.break_t)
		st.peak_rate = maxf(float(st.get("peak_rate", 0.0)), absf(rate))
		st.peak_turn = maxf(float(st.get("peak_turn", 0.0)), turn)
	elif int(st.end) >= 0:
		st.figures_done = true
	if i % 5 == 0:
		var g: Vector3 = tv.player_world()
		print(
			(
				"BRK %d t %.2f roll %.0f rate %.0f g %.1f turn %.1f kt %.0f agl %.0f thr %.2f decoys %d"
				% [
					i,
					now - float(st.break_t),
					roll,
					rate,
					float(fs.g),
					turn,
					float(fs.speed_kt),
					g.z - _ground(g),
					tv.throttle,
					tv.weapons.decoys.size()
				]
			)
		)


## The break started toward side `d` (-1 left, 1 right): the autopilot off, the throttle `thr` (MIL against an
## infrared missile), the bank by the height (LOW_BREAK_AGL).
func _break_start(st: Dictionary, i: int, d: float, thr: float) -> void:
	st.dir = d
	st.break = i
	st.break_t = tv._sim_time
	var g: Vector3 = tv.player_world()
	st.low = g.z - _ground(g) < LOW_BREAK_AGL
	st.bank = BREAK_BANK_LOW_DEG if st.low else BREAK_BANK_DEG
	st.held = false  # each break rolls in with full stick
	st.hold_for = INF
	_ev("break")
	tv.set_ap_switch(0, 0)
	tv.set_ap_switch(1, 0)
	_power(thr)


func _power(thr: float) -> void:
	if tv.throttle != thr:
		tv.throttle = thr
		tv._throttle_event()


## The break's figures against the sources (docs/ai.md §8.8): the peak g and the time to 8.5 g, the peak roll and
## turn rates.
func _break_figures(st: Dictionary) -> void:
	print(
		(
			"BREAK FIGURES peak g %.1f, 8.5 g after %.2f s, peak roll rate %.0f deg/s, peak turn %.1f deg/s"
			% [st.get("peak_g", 0.0), st.get("g85_t", -1.0), st.get("peak_rate", 0.0), st.get("peak_turn", 0.0)]
		)
	)


func _flares_film() -> void:
	var id := sim_mission("ramon_range")
	_fly.prepare(id)
	await _start(id)
	_played = tv.sounds.played.size()
	_hour(HOOK_HOUR)
	var ad: Node = load("res://shared/ai/air_defence.gd").of(tv)
	var j: Vector3 = tv.player_world()
	var at := Vector3(j.x + 5000.0, j.y, 0.0)
	await _put_low(j + Vector3(0, -20000, 0), 3000.0, 200.0)  # away while the team sets up
	var ents: Array = ad.spawn("strela", at)
	check(ents.size() == 1, "a Strela team")
	if ents.is_empty():
		return
	_team = ents[0]
	var site: Dictionary = ad.site_of(_team)
	site.site.set_skill(2)  # the crew's "high" skill (a pilot's AI level setting)
	await _cmds("SEMI", 4)
	await fly(tv, 1.0)
	await _put_low(Vector3(at.x, at.y + PAST_M, 0.0), LOW_AGL_M, LOW_MS)
	await ground_streamed(tv, 30000, 4)
	_rec_start()
	var st := {
		"launch": -1,
		"launch_t": 0.0,
		"end": -1,
		"end_t": 0.0,
		"hit": false,
		"hit_t": 0.0,
		"gone": false,
		"near": INF,
		"dist": INF,
		"counter": false,
		"flare": false,
		"decoyed": false,
		"consent": false,
		"break": -1,
		"break_t": 0.0,
		"bank": BREAK_BANK_DEG,
		"dir": 0.0,
		"roll": -1000.0,
		"p0": tv.sounds.played.size()
	}
	var each := func(i: int) -> bool:
		if _m == null and not site.flying.is_empty():
			_m = site.flying[0][0]
			st.launch = i
			st.launch_t = tv._sim_time
			_ev("launch")
		var since: float = tv._sim_time - float(st.launch_t) if int(st.launch) >= 0 else -1.0
		_track(st, i)
		# The defence at the MAW's warning, after the pilot's reaction (MAW_REACT): the break toward the missile's side
		# (into it), military power, and the consent to SEMI's "Counter" (Y): the program's flares in the pull; full
		# afterburner once the missile is over.
		if int(st.break) < 0 and int(st.end) < 0 and since >= MAW_REACT:
			var rel: Vector3 = _m.position(tv.weapons.now) - tv.player_world()
			_break_start(st, i, 1.0 if rel.dot(tv.weapons.own().right) >= 0.0 else -1.0, MIL)
			st.consent = true
			_tap(KEY_Y)
			_ev("consent")
		if int(st.break) >= 0:
			if int(st.end) >= 0:
				_power(1.0)
			_break_stick(st, i, int(st.end) >= 0 and tv._sim_time - float(st.end_t) > 1.5)
		# The cameras: the team's launch until the break, the cockpit through the roll (the horizon whipping round), then
		# the close wing shot (the bank, the vapour, the flares) and the chase shot in turn, both on the jet's upper side.
		var brk: float = tv._sim_time - float(st.break_t) if int(st.break) >= 0 else -1.0
		if brk < 0.0:
			_cut_to("team")
		elif brk < HUD_S:
			_cut_to("hud")
		else:
			_cut_to("wing" if int((brk - HUD_S) / WING_S) % 2 == 0 else "chase")
		if int(st.end) >= 0 and tv._sim_time - float(st.end_t) > 3.0:
			return true
		return since > 25.0
	await _shot("action", "the Strela at the Sufa", _cams.bind("team"), each, 50.0)
	_break_figures(st)
	print(
		(
			"OUTCOME flares: counter %s, flares %s, decoyed %s, closest %.1f m, %s"
			% [st.counter, st.flare, st.decoyed, st.near, "hit" if st.hit else "miss"]
		)
	)
	print("played: %s" % [tv.sounds.played.slice(int(st.p0))])


## The radio's phrase channel (flight_sounds.gd _channel_play, channel 101) silent, nothing queued.
func _radio_quiet() -> bool:
	var c: Dictionary = tv.sounds._channels.get(101, {})
	return c.is_empty() or c.queue.is_empty() and not (c.cur != null and is_instance_valid(c.cur) and c.cur.playing)


# --- the fight film --------------------------------------------------------------------------------------------------


func _rwr_film() -> void:
	var id := sim_mission("ramon_four_ship")
	_fly.prepare(id)
	await _start(id)
	_played = tv.sounds.played.size()
	_hour(HOOK_HOUR)
	var w = tv.weapons
	var rt: Node = tv.runtime
	var me := String(rt.player_entity().key)
	await _in_air(FIGHT_AGL, FIGHT_MS, LOW_AT, NORTH)
	for e in _jets():
		e.shield = false  # _in_air shields the flight: here every hit is the game's own
	await _cmds("SEMI", 4)
	_power(WAIT_THR)
	tv._set_time_factor(WAIT_FAST)
	await fly(tv, 40.0)
	var fa = tv.ai.flight_ai
	await _until(func() -> bool: return [2, 3, 4].all(func(k): return float(fa.state(k).slot_error) < 30.0), 120.0)
	tv._set_time_factor(1)
	print("slots: %s" % [[2, 3, 4].map(func(k): return snappedf(float(fa.state(k).slot_error), 0.1))])
	# The radio's phrase queue played out first (the wingmen's "in position", queued on the fast clock): a call made in
	# the fight goes out at once, as in a flight at the normal clock.
	await _until(_radio_quiet, 30.0)
	var o: Dictionary = w.own()
	# Behind the lead on the side away from the wingmen: the lead the MiG's nearest jet (its target).
	var mid := Vector3.ZERO
	for e in _jets():
		mid += rt._world_of(e) / maxf(_jets().size(), 1.0)
	for e in _jets():
		var rel: Vector3 = rt._world_of(e) - o.pos
		print("JET %s fwd %.0f right %.0f up %.0f" % [e.name, rel.dot(o.fwd), rel.dot(o.right), rel.z])
	var away := -1.0 if (mid - o.pos).dot(o.right) > 0.0 else 1.0
	var mg: Array = MIG.duplicate()
	var env := OS.get_environment("HOOK_MIG").split_floats(",", false)
	for k in mini(env.size(), mg.size()):
		mg[k] = env[k]
	print(
		(
			"MIG SETUP behind %.0f side %.0f up %.0f speed %.0f; the jet %.0f m/s"
			% [mg[0], mg[1], mg[2], mg[3], o.vel.length()]
		)
	)
	var mpos: Vector3 = o.pos - o.fwd * float(mg[0]) + o.right * away * float(mg[1]) + Vector3(0, 0, float(mg[2]))
	_mig = tv.ai.spawn("mig29a", mpos, float(tv.flight.state().heading), [], -1, {}, float(mg[3]))
	check(not _mig.is_empty(), "a MiG-29A behind")
	if _mig.is_empty():
		return
	var f = tv.ai.enemy_flight([_mig], o.pos, {})
	check(f != null, "flown as an enemy fighter")
	# Its bogey the lead (the training fight's "fight's on" vector, ai_flights.gd _step_enemy): no network, the MiG's
	# own radar and weapons from there.
	tv.ai.enemy_flights.back()["vector"] = func() -> Dictionary:
		var oo: Dictionary = w.own()
		return {"id": me, "pos": oo.pos, "vel": oo.vel}
	await ground_streamed(tv, 30000, 4)
	_rec_start()
	var t0: float = tv._sim_time
	var st := {
		"lock": -1,
		"launch": -1,
		"launch_t": 0.0,
		"end": -1,
		"end_t": 0.0,
		"hit": false,
		"hit_t": 0.0,
		"gone": false,
		"near": INF,
		"dist": INF,
		"counter": false,
		"flare": false,
		"decoyed": false,
		"call": "",
		"call_t": 0.0,
		"break": -1,
		"break_t": 0.0,
		"bank": BREAK_BANK_DEG,
		"dir": 0.0,
		"p0": tv.sounds.played.size(),
		"calls": 0,
		"roll": -1000.0,
		"shots": [],
		"dead_t": -1.0,
		"guns": false,
		"cam_t": 0.0,
		"pov_t": -1.0,
		"closest": INF
	}
	var each := func(i: int) -> bool:
		var now: float = tv._sim_time
		var shown: Array = w.rwr.display()
		if int(st.lock) < 0 and shown.any(func(x): return bool(x.get("active", false))):
			st.lock = i
			_ev("lock")
		for m in w.missiles:
			if not m.has_meta("hook_seen"):
				m.set_meta("hook_seen", true)
				print("MISSILE %s at %s (me %s)" % [m.weapon.get("name", "?"), m.target_key, me])
		# The next missile at the jet once the last one is over.
		if _m == null or (int(st.end) >= 0 and not st.hit and now - float(st.end_t) > 1.0):
			for m in w.missiles:
				if String(m.target_key) == me and m != _m and not m.ended:
					if _m != null:
						st.shots.append([String(_m.weapon.get("name", "?")), snappedf(float(st.near), 0.1), st.decoyed])
					_m = m
					_m_end = Vector3.INF
					st.merge(
						{
							"launch": i,
							"launch_t": now,
							"end": -1,
							"gone": false,
							"near": INF,
							"dist": INF,
							"decoyed": false,
							"break": -1,
							"guns": false
						},
						true
					)
					_ev("launch")
					print(
						(
							"missile %s at the jet, %.0f m"
							% [m.weapon.get("name", "?"), m.position(w.now).distance_to(tv.player_world())]
						)
					)
					break
		var since: float = now - float(st.launch_t) if int(st.launch) >= 0 else -1.0
		# The wingman's "break" as it is heard (its word's clip starting on the phrase channel, not when it is queued).
		# Any "break" counts as the lead's: the MiG is vectored at the lead.
		var cur = tv.sounds._channels.get(101, {}).get("cur")
		if cur is AudioStreamPlayer and is_instance_valid(cur) and cur.playing:
			var clip := String(cur.get_meta("played", ""))
			if "break" in clip and cur.get_instance_id() != int(st.calls):
				st.calls = cur.get_instance_id()
				st.call = clip
				st.call_t = now
				_ev("call")
				print("CALL heard %s" % clip)
		_track(st, i)
		# The break: toward the wingman's call (BREAK_REACT s after it), else across the missile's side 4 s after the
		# launch; military power against an infrared missile, else full. Once the missile is over: full afterburner and
		# the lift vector kept on the MiG (the guns defence: "lift vector on"), so the break reverses when it crosses to
		# the other side (its overshoot); wings level 2 s after the missile when there is no MiG.
		var called: bool = float(st.call_t) >= float(st.launch_t) and st.call != ""
		if (
			int(st.end) < 0
			and int(st.break) < 0
			and since >= 0.0
			and (called and now - float(st.call_t) >= BREAK_REACT or since > (DRY_CALL_S if _dry else 4.0))
		):
			var d := 0.0
			if called and "right" in String(st.call):
				d = 1.0
			elif called and "left" in String(st.call):
				d = -1.0
			else:
				var rel: Vector3 = _m.position(w.now) - tv.player_world()
				d = 1.0 if rel.dot(w.own().right) >= 0.0 else -1.0
			var ir: bool = int(_m.weapon.get("type", 0)) in w.DECOY_KINDS[w.Stores.FLARE]
			_break_start(st, i, d, MIL if ir else 1.0)
			_tap(KEY_Y)  # the consent to SEMI's "Counter": the program's flares in the pull
			_ev("consent")
		var mig_alive: bool = rt.entities.has(_mig.key) and int(_mig.state) < 3
		var gap_now: float = rt._world_of(_mig).distance_to(tv.player_world()) if mig_alive else INF
		var mig_rel: Vector3 = rt._world_of(_mig) - w.own().pos if mig_alive else Vector3.ZERO
		# The guns defence: no missile at the jet and the MiG behind it inside GUNS_M with its nose on it (its gun's lead
		# pursuit): the break into it at full power ("forcing an overshoot"), the lift vector kept on it.
		if (
			int(st.break) < 0
			and (_m == null or int(st.end) >= 0)
			and mig_alive
			and gap_now < GUNS_M
			and mig_rel.dot(w.own().fwd) < 0.0
			and String(f.state(1).get("phase", "")) == "lead"
		):
			st.guns = true
			_break_start(st, i, signf(mig_rel.dot(w.own().right)), 1.0)
			print("GUNS DEFENCE break, the MiG %.0f m" % gap_now)
		# Between a new missile's launch and its break the stick keeps its last position (the last break's pull).
		if int(st.break) >= 0:
			var over: bool = int(st.end) >= 0 and not st.hit or st.guns
			if over:
				_power(1.0)
				var side: float = mig_rel.dot(w.own().right)
				if (
					mig_alive
					and gap_now < REVERSE_M
					and absf(side) > REVERSE_SIDE_M
					and signf(side) != float(st.dir)
					and now - float(st.get("rev_t", -INF)) > 2.0
				):
					st.rev_t = now
					st.dir = signf(side)
					_ev("reverse")
					print("REVERSE toward the MiG, %.0f m, ahead %.0f" % [gap_now, mig_rel.dot(w.own().fwd)])
			_break_stick(
				st,
				i,
				(
					over
					and not (mig_alive and gap_now < REVERSE_M)
					and now - maxf(float(st.end_t), float(st.break_t)) > 2.0
				)
			)
		if mig_alive and gap_now < float(st.closest):
			st.closest = gap_now
		if mig_alive and gap_now < 1500.0:
			var ahead := mig_rel.dot(w.own().fwd)
			if float(st.get("ahead", 1.0)) < 0.0 and ahead >= 0.0 and gap_now < 600.0:
				_ev("overshoot")
				print("OVERSHOOT the MiG past, %.0f m" % gap_now)
			st.ahead = ahead
			if i % 6 == 0:
				print("MIG %d gap %.0f ahead %.0f %s" % [i, gap_now, ahead, f.state(1).get("phase", "?")])
		if not mig_alive and float(st.dead_t) < 0.0:
			st.dead_t = now
			_ev("mig_dead")
		# The cameras: beside the MiG before and at its launch (the missile off the rail), the pilot's eyes on the
		# smoke over the shoulder until the break, the cockpit through the roll (the horizon whipping round), then the
		# close wing shot (the bank, the vapour, the flares) and the chase shot in turn (WING_S each), both on the jet's
		# upper side; the MiG close: the pilot's eyes on it through the canopy (at most 3 s).
		var brk: float = now - float(st.break_t) if int(st.break) >= 0 else -1.0
		var flying: bool = _m != null and int(st.end) < 0
		if brk < 0.0 and (not flying or since < LAUNCH_S):
			_cut_to("launch")
		elif brk < 0.0:
			_cut_to("look")
			tv.views.snap = _snap_at(_m.position(w.now))
		elif brk < HUD_S:
			_cut_to("hud")
		elif brk < HUD_S + WING_S:
			_cut_to("wing")
			st.cam_t = now
		elif flying:
			if now - float(st.cam_t) > WING_S:
				_cut_to("chase" if _camname == "wing" else "wing")
				st.cam_t = now
		elif (
			not st.hit
			and mig_alive
			and gap_now < POV_M
			and (float(st.pov_t) < 0.0 or _camname == "pov" and now - float(st.pov_t) < 3.0)
		):
			# The MiG close: the pilot's eyes on it through the canopy (at most 3 s).
			if _camname != "pov":
				st.pov_t = now
				_ev("pov")
			_cut_to("pov")
			tv.views.snap = _snap_at(rt._world_of(_mig))
		elif st.hit:
			_cut_to("far")
			st.cam_t = now
		elif now - float(st.cam_t) > WING_S or _camname == "pov":
			_cut_to("chase" if _camname == "wing" else "wing")
			st.cam_t = now
		if i % 30 == 0:
			var gap := -1.0
			if mig_alive:
				gap = rt._world_of(_mig).distance_to(tv.player_world())
			print(
				(
					"T %.1f rwr %s mig %.0f m %s"
					% [
						now - t0,
						shown.map(func(x): return [x.get("active"), x.get("search"), x.get("launch")]),
						gap,
						f.state(1).get("phase", "?")
					]
				)
			)
		if st.hit and now - float(st.hit_t) > HIT_HOLD:
			return true
		if float(st.dead_t) >= 0.0 and now - float(st.dead_t) > 4.0:
			return true
		return now - t0 > HOOK_FIGHT_S
	await _shot("action", "the MiG-29A at the Sufa", _cams.bind("launch"), each, HOOK_FIGHT_S + 10.0)
	if _m != null:
		st.shots.append([String(_m.weapon.get("name", "?")), snappedf(float(st.near), 0.1), st.decoyed])
	_break_figures(st)
	print("MiG closest %.0f m" % st.closest)
	var pe: Dictionary = rt.player_entity()
	print(
		(
			"SHOTS %s, MiG %s, the jet: state %s"
			% [st.shots, "shot down" if float(st.dead_t) >= 0.0 else "flying", pe.get("state")]
		)
	)
	tv.scripted_stick = null
	print(
		(
			"OUTCOME rwr: lock %d launch %d call '%s' counter %s flares %s decoyed %s closest %.1f m, %s"
			% [st.lock, st.launch, st.call, st.counter, st.flare, st.decoyed, st.near, "hit" if st.hit else "miss"]
		)
	)
	print("played: %s" % [tv.sounds.played.slice(int(st.p0))])
