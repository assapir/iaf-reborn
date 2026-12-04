# Dev helper (not run by tools/test.sh): the takes of Modern IAF's two hook shorts (vertical phone films, 1080 x 1920;
# the hooks' rules: frame 0 the most intense moment), from a scripted camera director over the game's own AI and
# weapons (HOOK_FILM):
# - flares: the Sufa low over its weapons range, going away from a Strela-2M team (air_defence.gd spawn, the AI's own
#   drill and launch at the tail, docs/ai.md §15.8); the MAW's warning and the CMDS in SEMI ("Counter" at the launch,
#   modern-iaf/docs/ews.md §4); BREAK_REACT s after the launch the pilot breaks toward the missile's side on the
#   scripted stick, in afterburner, and consents (Y): the program's flares; whether the break or a flare beats the
#   missile is the game's own;
# - rwr: the Sufa leading Ramon's four-ship (ramon_four_ship) with a MiG-29A (the dev hook ai_flights.gd spawn and
#   enemy_flight, its own radar and missiles; its bogey the lead by the training fight's `vector`) MIG_BEHIND m behind:
#   its lock and launch on the RWR, the wingman's real "break" call (crates/iaf-ai flight.rs: the element mate sees
#   the launch), the CMDS in AUTO; the director breaks the jet BREAK_REACT s after the call is heard, toward it (or
#   across the missile's side 4 s after the launch without one), in afterburner; a pilot's-eye shot through the canopy
#   when the MiG comes within POV_M. The flight is not shielded: a hit is the game's own.
# Each take is one shot ("SHOT 1 action ..."; the start-up director's _shot) whose camera changes at the moments the
# director sets ("EV cam_<name> <frame>"); the key moments print "EV <kind> <frame>" (launch, counter, consent, flare,
# decoyed, call, break, miss, hit). The speech bus plays in the take and is also recorded alone (AudioEffectRecord,
# HOOK_SPEECH=<wav>, "EV rec <frame>" its first frame): the cut lifts the game's own calls over the bed with it.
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
## The fight film: the player's height (m above the ground) and speed, the MiG's start behind the lead (m) and above.
const FIGHT_AGL := 3500.0
const FIGHT_MS := 230.0
const MIG_BEHIND := 2500.0
const MIG_UP := 300.0
const MIG_SIDE := 1500.0
## The break: the bank (deg), the pull (stick), the reaction after the call or the launch (s).
const BREAK_BANK_DEG := 80.0
const BREAK_PULL := 1.0
const BREAK_REACT := 0.3
## The fight film's longest take after the MiG is put in the air (sim s).
const HOOK_FIGHT_S := 45.0
## A hit ends the take this long after it (s): the jet's end, then no more.
const HIT_HOLD := 4.5
## The MiG this close (m): the pilot's-eye shot of it through the canopy.
const POV_M := 1300.0
## Its lens across (deg): the MiG at a kilometre still a jet in the picture.
const POV_DEG := 45.0
## The flares film: the pilot consents to the CMDS's "Counter" (SEMI) as the missile comes within this (m).
const CONSENT_M := 600.0

var _dry := OS.get_environment("HOOK_DRY") == "1"
var _rec: AudioEffectRecord
## The camera the action shot shows now (a name of _cams), and the RWR close-up's head and lens (set before the shot).
var _camname := ""
var _rwr_snap := Vector2.ZERO
var _rwr_deg := 11.0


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
	if name == "rwr" or name == "hud" or name == "pov":
		_view(true)
		_body(name != "rwr")
		_no_hud = false
		tv.cockpit.hud.visible = true
		_lens(_rwr_deg if name == "rwr" else POV_DEG if name == "pov" else 0.0)
		tv.views.snap = _rwr_snap if name == "rwr" else Vector2(0.0, deg_to_rad(-2.0))
		if name == "pov":
			tv.views.snap = _mig_snap()
		_cam_fn = Callable()
	else:
		_view(false)
		_cam_fn = _cams.bind(name)


## The pilot's head turned to the MiG (the cockpit's head angles: right and up, rad; the neck's reach kept).
func _mig_snap() -> Vector2:
	if _mig.is_empty() or not tv.runtime.entities.has(_mig.key):
		return Vector2.ZERO
	var o: Dictionary = tv.weapons.own()
	var rel: Vector3 = tv.runtime._world_of(_mig) - o.pos
	var f: float = rel.dot(o.fwd)
	var r: float = rel.dot(o.right)
	var u: float = rel.dot(o.up)
	var yaw := clampf(atan2(r, f), deg_to_rad(-160.0), deg_to_rad(160.0))
	return Vector2(yaw, clampf(atan2(u, Vector2(f, r).length()), deg_to_rad(-30.0), deg_to_rad(80.0)))


## The RWR scope's close-up from the seat: the head and lens found while the picture is black.
func _find_rwr() -> void:
	_view(true)
	_body(false)
	await _close("RWR_scope", _rwr_deg)
	_rwr_snap = tv.views.snap if tv.views.snap != null else Vector2.ZERO
	print("RWR close-up: head %s" % _rwr_snap)
	_view(false)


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


## The cameras by name: [eye, look, fov] in the cameras' frame.
func _cams(name: String) -> Array:
	var j := _me()
	var ax := _axes()
	var f: Vector3 = ax[0]
	var r: Vector3 = ax[1]
	var flat := Vector3(f.x, f.y, 0.0).normalized()
	var side := Vector3(flat.y, -flat.x, 0.0)
	match name:
		"team":
			# Beside the gunner, at a man's height over the ground there: the launch (the tube's flash and smoke), then
			# the missile climbing after the jet.
			var tp: Vector3 = _locw(tv.runtime._world_of(_team))
			var to: Vector3 = j - tp
			var d := Vector3(to.x, to.y, 0.0).normalized()
			var eye: Vector3 = tp - d * 7.0 + Vector3(d.y, -d.x, 0) * 9.0
			eye.z = _gnd(eye) + 1.8
			var gunner: Vector3 = tp + Vector3(0, 0, 1.6)
			var m := _mpos()
			if m == Vector3.INF:
				return [eye, gunner + d * 4.0, 34.0]
			var k := clampf((m - tp).length() / 250.0, 0.0, 1.0)
			return [eye, (gunner + d * 4.0).lerp(m.lerp(j, 0.15), k), lerpf(34.0, 30.0, k)]
		"ahead":
			# Ahead of the jet and off its wing, looking back past it: the flares falling away, the missile coming.
			var eye2: Vector3 = j + flat * 30.0 + side * 4.0 + Vector3(0, 0, 7.0)
			return [eye2, j - flat * 150.0 + Vector3(0, 0, -10.0), 42.0]
		"chase":
			# Behind and above the jet, close: the break in the picture.
			var eye3: Vector3 = j - f * 45.0 + Vector3(0, 0, 9.0) - r * 6.0
			return [eye3, j + f * 30.0, 50.0]
		"six":
			# On the jet's far side from the missile (or the MiG), looking through the jet at it: the jet in front, what is
			# after it behind.
			var tgt: Vector3 = j - flat * 2000.0
			if _m != null and _m_end == Vector3.INF:
				tgt = _mpos()
			elif not _mig.is_empty() and tv.runtime.entities.has(_mig.key):
				tgt = _pos(_mig)
			var dir: Vector3 = (j - tgt).normalized()
			var eye4: Vector3 = j + dir * 38.0 + Vector3(0, 0, 6.0) + Vector3(dir.y, -dir.x, 0.0) * 6.0
			return [eye4, j.lerp(tgt, 0.02), 34.0]
		"miss":
			# Beside where the missile ended, the jet flying on.
			var e5: Vector3 = _mpos() if _m_end != Vector3.INF else j - flat * 200.0
			return [e5 + side * 160.0 + Vector3(0, 0, 25.0), e5.lerp(j, 0.5), 45.0]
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


## The break (st.dir: -1 left, 1 right) on the scripted stick: rolled to BREAK_BANK_DEG (damped by the roll rate) and
## pulled; wings level again when `level`.
func _break_stick(st: Dictionary, i: int, level: bool) -> void:
	var fs: Dictionary = tv.flight.state()
	var roll := float(fs.roll)
	var want := 0.0 if level else BREAK_BANK_DEG * float(st.dir)
	var rate := wrapf(roll - float(st.roll), -180.0, 180.0) * FPS if float(st.roll) > -999.0 else 0.0
	st.roll = roll
	var err := wrapf(want - roll, -180.0, 180.0)
	var x := clampf(err * 0.02 - rate * 0.005, -1.0, 1.0)
	var y := 0.1 if level else (BREAK_PULL if absf(err) < 35.0 else 0.15)
	tv.scripted_stick = Vector2(x, y)
	if i % 15 == 0:
		var g: Vector3 = tv.player_world()
		print(
			(
				"BRK %d roll %.0f pitch %.0f g %.1f kt %.0f agl %.0f"
				% [i, roll, float(fs.pitch), float(fs.g), float(fs.speed_kt), g.z - _ground(g)]
			)
		)


## The break started toward side `d` (-1 left, 1 right): the autopilot off, full afterburner.
func _break_start(st: Dictionary, i: int, d: float) -> void:
	st.dir = d
	st.break = i
	_ev("break")
	tv.set_ap_switch(0, 0)
	tv.set_ap_switch(1, 0)
	tv.throttle = 1.0
	tv._throttle_event()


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
	if not _dry:
		await _find_rwr()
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
		# The defence at the warning, BREAK_REACT s after the launch: the break toward the missile's side (into it) and
		# the pilot's consent to SEMI's "Counter" (Y): the program's flares.
		if int(st.break) < 0 and int(st.end) < 0 and since >= BREAK_REACT:
			var rel: Vector3 = _m.position(tv.weapons.now) - tv.player_world()
			_break_start(st, i, 1.0 if rel.dot(tv.weapons.own().right) >= 0.0 else -1.0)
			st.consent = true
			_tap(KEY_Y)
			_ev("consent")
		if int(st.break) >= 0:
			_break_stick(st, i, int(st.end) >= 0 and tv._sim_time - float(st.end_t) > 1.5)
		# The cameras: the team's launch until 2.2 s after it, behind the jet as it breaks to 4.4 s, the cockpit to 6 s,
		# then ahead of the jet looking back at the missile; after its end or pass, beside it, then behind the jet.
		if int(st.end) >= 0:
			_cut_to("chase")
		elif since < 2.2:
			_cut_to("team")
		elif since < 4.4:
			_cut_to("chase")
		elif since < 6.0:
			_cut_to("hud")
		else:
			_cut_to("six")
		if int(st.end) >= 0 and tv._sim_time - float(st.end_t) > 3.0:
			return true
		return since > 25.0
	await _shot("action", "the Strela at the Sufa", _cams.bind("team"), each, 50.0)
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
	await _cmds("AUTO", 2)
	if not _dry:
		await _find_rwr()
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
	var mpos: Vector3 = o.pos - o.fwd * MIG_BEHIND + o.right * away * MIG_SIDE + Vector3(0, 0, MIG_UP)
	_mig = tv.ai.spawn("mig29a", mpos, float(tv.flight.state().heading), [])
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
		"dir": 0.0,
		"p0": tv.sounds.played.size(),
		"calls": 0,
		"roll": -1000.0,
		"shots": [],
		"dead_t": -1.0,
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
							"break": -1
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
		# launch; wings level again 2 s after the missile is over.
		var called: bool = float(st.call_t) >= float(st.launch_t) and st.call != ""
		if (
			int(st.end) < 0
			and int(st.break) < 0
			and since >= 0.0
			and (called and now - float(st.call_t) >= BREAK_REACT or since > 4.0)
		):
			var d := 0.0
			if called and "right" in String(st.call):
				d = 1.0
			elif called and "left" in String(st.call):
				d = -1.0
			else:
				var rel: Vector3 = _m.position(w.now) - tv.player_world()
				d = 1.0 if rel.dot(w.own().right) >= 0.0 else -1.0
			_break_start(st, i, d)
		if int(st.break) >= 0:
			_break_stick(st, i, int(st.end) >= 0 and now - float(st.end_t) > 2.0)
		var mig_alive: bool = rt.entities.has(_mig.key) and int(_mig.state) < 3
		var gap_now: float = rt._world_of(_mig).distance_to(tv.player_world()) if mig_alive else INF
		if mig_alive and gap_now < float(st.closest):
			st.closest = gap_now
		if i % 6 == 0 and gap_now < 1200.0:
			var rel: Vector3 = rt._world_of(_mig) - w.own().pos
			print("MIG %d gap %.0f ahead %.0f %s" % [i, gap_now, rel.dot(w.own().fwd), f.state(1).get("phase", "?")])
		if not mig_alive and float(st.dead_t) < 0.0:
			st.dead_t = now
			_ev("mig_dead")
		# The cameras: the RWR scope from the lock to 1.2 s after the wingman's call, behind the jet through the break,
		# over its tail toward the missile, beside the missile's end; between missiles, over the tail toward the MiG
		# and behind the jet in turn (3 s each).
		if int(st.launch) >= 0 and int(st.end) < 0:
			if since < 1.0 or called and now - float(st.call_t) < 1.2 and since < 3.0:
				_cut_to("rwr")
			elif since < 4.5:
				_cut_to("chase")
			elif now - float(st.cam_t) > 2.0 or _camname == "rwr":
				_cut_to("six" if _camname != "six" else "chase")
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
			tv.views.snap = _mig_snap()
			st.cam_t = now
		elif int(st.end) >= 0 and now - float(st.end_t) < 2.2:
			_cut_to("miss")
			st.cam_t = now
		elif st.hit:
			_cut_to("far")
			st.cam_t = now
		elif int(st.lock) >= 0 and int(st.launch) < 0:
			_cut_to("rwr")
		elif now - float(st.cam_t) > 3.0:
			_cut_to("chase" if _camname == "six" else "six")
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
	await _shot("action", "the MiG-29A at the Sufa", _cams.bind("six"), each, HOOK_FIGHT_S + 10.0)
	if _m != null:
		st.shots.append([String(_m.weapon.get("name", "?")), snappedf(float(st.near), 0.1), st.decoyed])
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
