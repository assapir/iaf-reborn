# Dev helper (not run by tools/test.sh): the shots of Modern IAF's promotional short (the three playable jets: the
# Adir, the Sufa and the Barak; in the style of air-force and makers' commercials) from a scripted camera director,
# for Godot's movie writer. Each shot prints "SEG <n> <first frame> <last frame>" (process frames from the start: the
# movie's frames) to cut its clip from; between shots the picture is black (the loads, the waits). The shots by
# their number in the film:
#   1 the Adir's nose and canopy, long lens, dawn (on Nevatim's runway, Scramble's runway start), engine spooling up;
#   2 the pair of Adirs in silhouette on the runway, the rising sun just above them, a long lens from low on the ground;
#   3 the Adir's cockpit on the runway, the panoramic display lit, the head panning from the canopy's frame to it;
#   4 the Adir's take-off from a camera car tracking low beside it on the sun's side, afterburner, to 2.5 s after
#     lift-off;
#   5 / 6 the Sufa from ahead and above / the Barak from its right rear quarter (its tail number) in the four-ship,
#     long lens from a camera ship
#     (ramon_four_ship in tight echelon left: Kidon 1-1 the Barak flown, 1-2 a Sufa, 1-3 the Adir, 1-4 a Sufa; in
#     memory only);
#   7 the four-ship from its right rear quarter, the camera ship overtaking it, long lens, low over the Negev;
#   8 the Re'em's boom latched in the Barak's receptacle, from beside the jet (held on its station, as
#     _refuel_shot.gd);
#   9 the HUD's radar lock on a MiG-29A ahead jinking hard (the gun selected), the cockpit's lens narrowed to the HUD;
#     10 the Python 5 off the Barak's rail at a second MiG breaking toward the sun with flares, from a camera ship
#     beside the Barak, then the MiG against the sky from a camera ship ahead of it, the missile turning after it, its
#     fireball and break-up (_break_up); 11 a hard break, from a camera ship flying straight on behind it, then the
#     flares from a camera ship above the turn; 12 a gun burst at a MiG-29A breaking and reversing, the Barak rolling
#     and pulling lead after it, from beside and ahead of the Barak (the rounds streaming past the lens), then the
#     MiG's end from ahead of it, the Barak pulling up over the wreck (20 km on, clear of the flares). The MiGs (and
#     the Barak in 11 and 12) are flown by the director (Kin: rate-limited roll and g, the path bent by lift and
#     gravity), so every take is the same;
#   13 the four-ship's low pass, from a camera 90 m up beside its track;
#   14 night over Beersheba through the Barak's goggles, the head turned to the wingman over the tail, the city's
#     lights below (filmed last: the hour);
#   15 the Adir in the setting sun from its front quarter, the sky above it (the cut lays the title card over it);
#   16 the Adir at sunset, the camera swinging toward abeam (15 and 16 above the cumulus, the sun SUN_DEG up).
# The air shots from 5 to 13 are in the low sun of the morning (AIR); the speech bus is muted (the cut lays the same
# game calls over the picture, ducking the engine under them). Each key moment prints "EV <kind> <frame>" for the cut.
# PROMO_SHOTS=1,2,... films those only (default all); PROMO_STILLS=<dir> also saves three frames of each shot
# (<n>_<frame>.png; shot 8: its contact). A real render, one at a time:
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
	3: 6.0,
	4: 36.0,
	5: 7.0,
	6: 6.0,
	7: 7.0,
	8: 120.0,
	9: 5.0,
	10: 5.0,
	11: 5.0,
	12: 4.0,
	13: 9.0,
	14: 5.0,
	15: 7.0,
	16: 7.0
}
const DAWN := 6.1
## Shot 2's sun this high above the horizon, deg: just above the jets in the long lens.
const SIL_SUN_DEG := 1.6
## The air shots' hour: the sun low in the east.
const AIR := 6.35
## The last shots' sun this high above the horizon, deg.
const SUN_DEG := 8.0
## The title shot's camera: this far from the Adir (m), this far below it, aimed this far above it, its lens (deg):
## the jet under the title, the horizon near the picture's foot.
const CARD_DIST := 130.0
const CARD_BELOW := 1.6
const CARD_AIM := 4.9
const CARD_FOV := 16.0
## The last shots' start: over Beersheba above the cumulus' tops, UTM m.
const SUNSET_AT := Vector3(668500, 3449000, 4500)
## The four-ship's start: south of Beersheba on its plain, heading north (the morning sun on the jets' right, the
## cameras' side; the flight in echelon left), LOW_AGL m above the ground (UTM m).
const LOW_AT := Vector3(664000, 3425000, 0)
const NORTH := 0.0
const LOW_AGL := 60.0
## The four-ship's speed, m/s (about Mach 0.68).
const HOLD_SPEED := 230.0
## The boom shot's camera and its aim in the receiver's frame (x right, y up, z aft; m).
const BOOM_EYE := Vector3(-17.0, 0.5, 9.0)
const BOOM_LOOK := Vector3(0.0, 3.0, -1.0)
## The boom shot's camera drift, m a second in the receiver's frame (toward the jet, forward and up).
const BOOM_DRIFT := Vector3(0.3, 0.35, -1.4)
## sim.bdb's Objects ids (data/db/units/*.json "number").
const SUFA := 1
const BARAK := 2
const ADIR := 3
## The gun's station in the stores (player_weapons.gd gun_trigger).
const GUN_STATION := 9
## The gun shot's MiG this far ahead (m), GUN_UP m above the flight path (negative: below): the rounds pass just
## over it (the game's per-round strikes are swapped out for the shot; _break_up makes the MiG's end).
const GUN_AT := 150.0
const GUN_UP := -2.5
## The burst's length, frames.
const GUN_BURST := 24
## The MiG's end this many frames into the burst (and the rounds' time of flight): its first rounds strike it first.
const GUN_KILL := 18
## The gun shot's burst camera: GUN_SIDE (aside, ahead, up m) from the Barak in its frame (off its left side, ahead of
## it, a little above: the rounds' stream passes the lens and runs to the MiG across the picture), its lens (deg);
## its hit camera: GUN_CAM (aside, ahead, up m) from the MiG, looking back at it, its lens (the approved effects'
## size, as KILL_FOV_HIT). The rounds past the MiG are not drawn (ROUNDS_SHOWN): the stream ends at it.
const GUN_SIDE := Vector3(-6.0, 30.0, 2.0)
const GUN_SIDE_FOV := 20.0
const GUN_CAM := Vector3(30.0, 100.0, -6.0)
const GUN_FOV := 32.0
## The rounds' strikes on the MiG: the game's own strike (damage_effects.gd SMALL_FIRE_M, a 4 m fire), each frame over
## the last GUN_STRIKES frames before its end.
const GUN_STRIKE_M := 4.0
const GUN_STRIKES := 12
## The tracers drawn this many px wide (at 1080 lines; the game's 2.4, player_weapons.gd TRACER_SHADER px) for the gun
## shot only: as a film camera's exposure blooms a tracer (the game's hairlines read faint in the cut).
const GUN_TRACER_PX := 6.0
## The rounds' speed over the jet's (m/s; the M61's muzzle speed): their time of flight to GUN_AT sets the MiG's end.
const ROUND_SPEED := 1030.0
## The share of the way to the MiG the rounds are drawn over (_pre_draw; all of it: the tracers' streaks, of a fixed
## angular width, read in the long lens).
const ROUNDS_SHOWN := 1.0
## The HUD shots' focal length, times the 3D cockpit's wide view's (_hud_lens).
const HUD_ZOOM := 4.0
## The HUD shots' head raised this much, deg, and turned this much: the panel's two displays at the picture's foot
## (left and right) just outside it, as the cut crops the picture's edges.
const HUD_HEAD_DEG := 7.4
const HUD_YAW_DEG := -0.4
## The missile shot's MiG this far ahead of the Barak (m), KILL_UP m above it.
const KILL_AT := 420.0
const KILL_UP := -20.0
## The launch camera: LAUNCH_OFF (aside on the rail's side, back, up m) from the Barak in its heading frame, its lens
## (deg). RAIL_SIDE: the Python 5's rail, right (1) or left (-1) of the jet's centre line (printed at the launch).
const LAUNCH_OFF := Vector3(12.0, 22.0, 4.0)
const LAUNCH_FOV := 34.0
const RAIL_SIDE := -1.0
## The trigger pulled this many frames into shot 10.
const LAUNCH_AT := 8
## The kill camera from the missile this far short of the MiG (m): KILL_OFF (aside on the sun's side, ahead, up m)
## from the MiG in its heading frame, aimed KILL_AIM m above it, its lens (deg); from the hit the lens widens to
## KILL_FOV_HIT over KILL_ZOOM s (eased): the break-up seen near the size the approved effects were judged at (A148:
## about 120 m off in a 30° lens): its fragments' streaks and the missile's smoke in proportion.
const KILL_SWITCH := 330.0
const KILL_OFF := Vector3(22.0, 110.0, -9.0)
const KILL_AIM := 2.0
## The kill camera aimed this far behind the MiG (m): the missile's way in kept in the picture.
const KILL_LEAD := 25.0
const KILL_FOV := 17.0
const KILL_FOV_HIT := 25.0
const KILL_ZOOM := 0.4
## The kill cameras fly on from the hit at this share of the MiG's speed (shot 10; GUN_RECEDE shot 12's), looking back:
## the break-up drifting back from the approved size, not shrinking away.
const KILL_RECEDE := 0.3
const GUN_RECEDE := 0.3
## The missile shot's height above the ground (m).
const KILL_AGL := 2500.0
## The break's first pair of flares, frames into shot 11 (the call first, then the roll), then a pair every
## FLARE_EVERY frames, FLARES pairs in all: a quick salvo as the pull builds, the whole of it inside the cut's 2 s.
const FLARES_AT := 66
const FLARE_EVERY := 3
const FLARES := 6
## The break (shot 11, the Barak flown by the director): straight until BREAK_AT frames in (the cut's first frames),
## then a snap roll to BREAK_BANK deg left (BREAK_ROLL rad/s, 320°/s, reached at BREAK_ROLL_ACC rad/s²: past 80° in
## 0.33 s) and a pull to BREAK_G at BREAK_ONSET g/s.
const BREAK_AT := 28
const BREAK_BANK := 90.0
const BREAK_G := 7.5
const BREAK_ROLL := 5.6
const BREAK_ROLL_ACC := 40.0
const BREAK_ONSET := 15.0
## The break's first camera ship, to the flares: BRK_CHASE (aside, right positive; back; up m) from the Barak at the
## shot's start, flying straight on at its speed (not turning with it), its aim following the jet BRK_LAG s late: the
## roll seen from the left rear quarter (inside the turn: the jet's back turns to the lens), the pull carrying the jet
## across the picture and its nose round against the horizon; its lens (deg).
const BRK_CHASE := Vector3(-25.0, 40.0, 10.0)
const BRK_CHASE_FOV := 28.0
const BRK_LAG := 0.2
## From the flares on ("abeam", a cut of its own), the camera ship BRK_CAM (aside, right positive; back; up m) from the
## Barak in its heading frame at the break (moving with the jet, not turning with it), above the turn and inside it:
## the flares peeling away behind and outside the turn across the picture; aimed BRK_AIM (aside, back m) from the jet,
## its lens (deg).
const BRK_CAM := Vector3(-14.0, 34.0, 40.0)
const BRK_AIM := Vector2(4.0, 10.0)
const BRK_FOV := 34.0
## The night shot (14): put in the air NIGHT_AT (south of Beersheba, heading north) NIGHT_AGL m up, the flight closed
## up, filmed once past NIGHT_PAST (UTM north, just past the city's centre: its lights behind and below the wingman),
## at NIGHT_HOUR o'clock, NIGHT_SETTLE s for the lights and the exposure; the head on the wingman, NIGHT_YAW_OFF and
## NIGHT_PITCH_OFF deg off it.
const NIGHT_AT := Vector3(668500, 3415000, 0)
const NIGHT_PAST := 3456500.0
const NIGHT_AGL := 700.0
const NIGHT_HOUR := 22.0
const NIGHT_SETTLE := 5.0
const NIGHT_YAW_OFF := 3.0
const NIGHT_PITCH_OFF := -4.0
## The goggles' field's radius this many px below the picture's top (shot 14's lens); its soft rim fades out above it.
const NIGHT_MARGIN := 40.0
## The director's jets (Kin): a fighter's full roll rate (rad/s, 240°/s), its roll acceleration (rad/s²), the load
## factor's onset (g/s), gravity (m/s²), the chase's error closing rate (1/s).
const KIN_ROLL := 4.2
const KIN_ROLL_ACC := 14.0
const KIN_ONSET := 10.0
const KIN_G := 9.81
const KIN_KP := 2.0
## The MiG's escapes, rows [from s into the shot, bank deg (right positive), load factor g]. Shot 9's: hard jinks
## left and right in the HUD (the first a half one: the MiG swings within 4° of the boresight). Shot 10's (banks times
## the sun's side): a break toward the sun at full g as the Python 5 comes off the rail, a reversal, a pull. Shot
## 12's: a hard break right and a reversal left before the burst (the chase tracks it within 0.6°). Tuned on the same
## steps offline.
const JINK_9 := [
	[0.0, 0.0, 1.0], [0.3, 78.0, 3.9], [0.6, -78.0, 3.9], [1.65, 78.0, 3.9], [2.7, -78.0, 3.9], [3.75, 78.0, 3.9]
]
const BREAK_10 := [[0.0, 0.0, 1.0], [0.2, 80.0, 7.5], [1.5, -70.0, 7.0], [2.4, 85.0, 8.0]]
const BREAK_12 := [[0.0, 0.0, 1.0], [0.15, 80.0, 7.5], [0.8, -80.0, 7.0], [1.45, -65.0, 5.5]]
## The MiG's flares in shot 10: a pair every MIG_FLARE_EVERY frames from MIG_FLARE_AT on, MIG_FLARES pairs.
const MIG_FLARE_AT := 10
const MIG_FLARE_EVERY := 6
const MIG_FLARES := 5
## The low pass's camera this far beside the flight's track (m), LOW_CAM_UP m above the ground (a little
## above the flight: the desert behind the jets, not the sky).
const LOW_SIDE := 140.0
const LOW_CAM_UP := 90.0
## The four-ship shot's lens (deg).
const WIDE_FOV := 28.0
## Shots 1 and 2: the lens narrowing by this share a second (a slow push-in); shot 1's faster (NOSE_PUSH), its camera
## sliding NOSE_SLIDE m a second across the nose.
const PUSH_IN := 0.006
const NOSE_PUSH := 0.035
const NOSE_SLIDE := 4.0

var tv: Node
## flight/fly.gd, loaded at the run (it needs the Settings autoload).
var _fly: GDScript
var _cam: Camera3D
## The shot's camera: a Callable giving [eye, look, fov] (the cameras' frame, _loc; deg), [eye, look, up, fov] (the
## camera's up, the cameras' frame) or a Transform3D and fov; empty: the game's.
var _cam_fn := Callable()
## Seconds into the shot being filmed.
var _shot_t := 0.0
var _black: ColorRect
var _want: Array = []
var _stills := ""
var _tk: Node
var _rc := Vector3.ZERO
## The cockpit's HUD / helmet symbols hidden (shot 3: drawn flat on the screen, they float over the panel as the head
## pans).
var _no_hud := false
## The height above the ground the stick holds, m (-1: none).
var _hold_agl := -1.0
## Shot 12's MiG while the gun fires: the rounds near and past it are not drawn (empty: all are).
var _rounds_end: Dictionary = {}
## Jets (entities) hidden from the picture while a shot is filmed.
var _hidden: Array = []
## The cockpit's zoom before the HUD shot's lens (the night shot's own view).
var _zoom0 := 0.0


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
	s.ignore_close = true  # a close request mid-take (from the desktop) would quit the take at its load
	var top := CanvasLayer.new()
	top.layer = 128
	root.add_child(top)
	_black = ColorRect.new()
	_black.color = Color.BLACK
	_black.set_anchors_preset(Control.PRESET_FULL_RECT)
	top.add_child(_black)
	RenderingServer.frame_pre_draw.connect(_pre_draw)
	AudioServer.set_bus_mute(AudioServer.get_bus_index("IafSpeech"), true)
	if _any([1, 2, 3, 4]):
		await _adir_runway()
	if _any([5, 6, 7, 8, 9, 10, 11, 12, 13, 14]):
		await _four_ship()
	if _any([15, 16]):
		await _sunset()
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
		_shot_t = i / FPS
		if each.is_valid():
			if each.call(i) == true:  # the shot's own end
				break
		if _stills != "" and (i == still or still < 0 and i in [count * 3 / 20, count / 2, count * 17 / 20]):
			RenderingServer.frame_post_draw.connect(_still.bind("%d_%d" % [n, i]), CONNECT_ONE_SHOT)
		await process_frame
	print("SEG %d %d %d" % [n, f0, Engine.get_process_frames()])
	_black.visible = true
	_cam_fn = Callable()


## A key moment of the film for the cut (its score's cues).
func _ev(kind: String) -> void:
	print("EV %s %d" % [kind, Engine.get_process_frames()])


func _still(n: Variant) -> void:
	var img := root.get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	img.save_png(_stills.path_join("%s.png" % str(n)))


func _pre_draw() -> void:
	for e in _hidden:
		if e.get("node") != null:
			e.node.visible = false
	if _no_hud and is_instance_valid(tv):
		tv.cockpit.hud.visible = false
	if _hold_agl > 0.0 and is_instance_valid(tv):
		# The height above the ground held by the stick (low over the plain).
		var me: Vector3 = tv.player_world()
		var vs: float = float(Vector3(tv.flight.state().velocity).y)
		var err: float = _ground(me) + _hold_agl - me.z
		var want := clampf(err * 0.1, -35.0, 35.0)  # the climb or descent asked, m/s
		tv.scripted_stick = Vector2(0.0, clampf(err * 0.002 + (want - vs) * 0.03, -0.35, 0.35))
		# The speed held by the throttle: below the transonic vapour cone's onset (vapour_fx.gd, Mach 0.86) and slow
		# enough for the wingmen to close up.
		var spd: float = Vector3(tv.flight.state().velocity).length()
		tv.throttle = clampf(0.45 + (HOLD_SPEED - spd) * 0.03, 0.05, 0.9)
		tv._throttle_event()
	if not _rounds_end.is_empty() and is_instance_valid(tv):
		# The rounds hidden from ROUNDS_SHOWN of the way to the MiG on, and all of them once it is gone: the ones past it
		# hung in the sky beyond the wreck.
		var reach := -1.0
		if tv.runtime.entities.has(_rounds_end.key):
			reach = (tv._entity_scene_pos(_rounds_end) - tv.rig.position).length() * ROUNDS_SHOWN
		for n in tv.weapons._round_nodes:
			if n.visible and (n.position - tv.rig.position).length() > reach:
				n.visible = false
	if not _cam_fn.is_valid() or not is_instance_valid(_cam) or not is_instance_valid(tv):
		return
	var r: Array = _cam_fn.call()
	var xf: Transform3D
	if r[0] is Transform3D:
		xf = r[0]
	else:
		var e3: Vector3 = tv.to_global(_sc(r[0]))
		var up: Vector3 = Vector3.UP if r.size() < 4 else tv.to_global(_sc(r[0] + r[2])) - e3
		xf = Transform3D(Basis.looking_at(tv.to_global(_sc(r[1])) - e3, up), e3)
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


## The HUD shots' lens: the 3D cockpit's view narrowed to HUD_ZOOM times its wide view's focal length (the zoom keys'
## steps, cockpit.gd view_3d_focal), the head raised HUD_HEAD_DEG: the HUD's glass and the canopy's bow fill the
## picture, drawn at the full resolution.
func _hud_lens() -> void:
	var c = tv.cockpit
	var w: float = c.get_viewport_rect().size.x / 2.0
	var wide := w / tan(deg_to_rad(c.VIEW_3D_WIDE_DEG) / 2.0)
	var narrow := w / tan(deg_to_rad(c.VIEW_3D_NARROW_DEG) / 2.0)
	var tf := clampf(c.true_scale_focal(), wide, narrow)
	var f := wide * HUD_ZOOM
	var t := log(f / wide) / log(tf / wide) if f <= tf else 1.0 + log(f / tf) / log(narrow / tf)
	c.zoom = c.ZOOM_MIN + (c.ZOOM_MAX - c.ZOOM_MIN) * t
	tv.views.set_head(Vector2(0.0, deg_to_rad(HUD_HEAD_DEG)))


## The HUD shot's head: a slow drift and a light buffet about the HUD lens's place (the picture alive, the glass moving
## against the sky).
func _sway(i: int) -> void:
	var t := i / FPS
	var yaw := HUD_YAW_DEG + 0.1 * sin(t * 0.9) + 0.08 * sin(t * 11.0)
	var pitch := HUD_HEAD_DEG + 0.3 * sin(t * 1.3) + 0.1 * sin(t * 13.0)
	tv.views.set_head(Vector2(deg_to_rad(yaw), deg_to_rad(pitch)))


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


## The cameras' frame: the scene's (where the jets are drawn; small numbers about the floating origin) in the world's
## axis order (east, north, up). In the world frame a float32 coordinate 3,400 km north steps by 0.25 m: a camera
## built there jittered by a frame's rounding against the jets.
func _loc(scene: Vector3) -> Vector3:
	return Vector3(scene.x, -scene.z, scene.y)


## A cameras'-frame point in the scene frame.
func _sc(l: Vector3) -> Vector3:
	return Vector3(l.x, l.z, -l.y)


## The player's jet where it is drawn, in the cameras' frame.
func _me() -> Vector3:
	return _loc(tv.rig.position)


## A jet where it is drawn, in the cameras' frame.
func _pos(e: Dictionary) -> Vector3:
	return _loc(tv._entity_scene_pos(e))


## A world point in the cameras' frame.
func _locw(w: Vector3) -> Vector3:
	return _loc(tv.world_to_scene(w))


## The ground's height under a cameras'-frame point, in that frame.
func _gnd(l: Vector3) -> float:
	return _ground(tv.scene_to_world(_sc(l)))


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


# --- The Adir at Nevatim -------------------------------------------------------------------------------------------


## Shots 1, 2, 3 and 4: Scramble's runway start at Nevatim (the Adir lined up), at dawn.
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
	var w: Vector3 = _me()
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
		var eye: Vector3 = w + fwd * 70.0 - right * (36.0 - t[0] * NOSE_SLIDE) + Vector3(0, 0, 1.6)
		return [eye, w + fwd * 4.5 + Vector3(0, 0, 1.4), 3.4 * (1.0 - NOSE_PUSH * t[0])]  # a push-in
	await _film(1, nose, spool)
	# 2: the pair in silhouette on the runway, the sun SIL_SUN_DEG up just above them: a long lens low on the ground,
	# on the line from the pair away from the sun, the jets filling most of the picture's width.
	# Back from DAWN (before sunrise the scene's light is the moon's).
	var h := DAWN
	while h > DAWN - 1.0 and _any([2]):
		_hour(h)
		await frames(2)
		if rad_to_deg(asin(_to_sun().z)) < SIL_SUN_DEG:
			break
		h -= 0.02
	var sun := _to_sun()
	var sflat := Vector3(sun.x, sun.y, 0).normalized()
	var mid: Vector3 = w
	for e in _jets():
		mid = (w + _pos(e)) / 2.0
	var span: float = absf((mid - w).dot(Vector3(-sflat.y, sflat.x, 0))) * 2.0 + 16.0
	var vfov := 2.0 * rad_to_deg(asin(sun.z)) + 1.2  # the sun in the picture's middle, the jets low in it
	var dist: float = span / (0.7 * 2.0 * tan(deg_to_rad(vfov) / 2.0) * 16.0 / 9.0)
	print("silhouette: sun %.1f deg up, %.0f m, fov %.1f" % [rad_to_deg(asin(sun.z)), dist, vfov])
	var sil := func() -> Array:
		t[0] += 1.0 / FPS
		var eye: Vector3 = mid - sflat * dist + Vector3(-sflat.y, sflat.x, 0) * (t[0] * 0.4)
		eye.z = _gnd(eye) + 0.8
		var aim: Vector3 = eye + sflat * dist
		aim.z = eye.z + dist * tan(deg_to_rad(vfov * 0.5 - 0.6))
		return [eye, aim, vfov * (1.0 - PUSH_IN * t[0])]  # a slow push-in
	await _film(2, sil)
	_hour(DAWN)
	# 3: the cockpit, the panoramic display lit, the head panning from the canopy's frame down to it.
	_view(true)
	var pan := func(i: int):
		var k := clampf(i / (LEN[3] * FPS), 0.0, 1.0)
		k = k * k * (3.0 - 2.0 * k)
		tv.views.set_head(Vector2(deg_to_rad(lerpf(-48.0, -14.0, k)), deg_to_rad(lerpf(-6.0, -22.0, k))))
		return false
	_no_hud = true
	tv.cockpit.helmet_power = false  # the helmet's symbols too (cockpit.gd helmet_dark)
	await _film(3, Callable(), pan)
	tv.cockpit.helmet_power = true
	_no_hud = false
	_view(false)
	# 4: the roll and the lift-off, from a camera car tracking low beside the jet on the sun's side (the jet lit; the far
	# side's hardened shelters, open shells, are behind the camera), a long lens keeping the jet large; the afterburner
	# lit. Ends 2.5 s after lift-off. The cut grades its grey western sky to the dawn of shots 1 and 2.
	tv.throttle = 1.0
	tv._throttle_event()
	tv.brakes = false
	await fly(tv, 5.0)
	var up := [-1]
	var roll := func(i: int):
		if i == 0:
			_ev("ab")
		var kt: float = float(tv.flight.state().get("speed_kt", 0.0))
		var pitch: float = float(tv.flight.state().get("pitch", 0.0))
		tv.scripted_stick = Vector2(0.0, clampf((12.0 - pitch) * 0.05, -0.3, 0.4)) if kt > 150.0 else null
		if up[0] < 0 and not bool(tv.flight.state().get("on_ground", true)):
			up[0] = i
			_ev("wheels_up")
		return up[0] >= 0 and i - up[0] > int(2.5 * FPS)
	var lit := right * signf(sflat.dot(right))  # the runway's side toward the sun
	var car := func() -> Array:
		var j: Vector3 = _me()
		var eye: Vector3 = j + lit * 75.0 - fwd * 10.0
		eye.z = maxf(_gnd(eye) + 1.0, j.z - 0.5)  # low: the jet against the horizon, not the cloud base
		return [eye, j + Vector3(0, 0, 1.6), 11.0]
	await _film(4, car, roll)
	await _let_go()


# --- The four-ship at Ramon ----------------------------------------------------------------------------------------


func _four_ship() -> void:
	var s := settings()
	var id := sim_mission("ramon_four_ship")
	var db: String = s.records_db()
	for u in ["f16i", "f16d"]:
		var rec := ProjectSettings.globalize_path("res://data/db/units/%s.json" % u)
		var lo: String = IafBriefing.put(rec, "", 2, "python-5", true)
		lo = IafBriefing.put(rec, lo, 3, "aim-120", true)
		IafPilotLog.set_loadout(db, s.pilot(), u, lo)
	_fly.prepare(id)
	# Kidon 1-1, the player's jet, the Barak (its own model: the AI's F-16s are drawn as the Sufa), 1-3 the Adir.
	var m: Dictionary = s.mission_files_override[0].data
	var n := 0
	for e in m.entities.items:
		if int(e.get("0x2c6", -1)) == SUFA:
			n += 1
			if n == 1:
				e["0x2c6"] = BARAK
			elif n == 3:
				e["0x2c6"] = ADIR
	_fly.set_jet(m)  # the player's jet now the Barak: its model and cockpit
	_fly.arm(m, s.load_json("res://data/missions/ramon_four_ship.json"))
	for u in ["f16i", "f16d"]:
		IafPilotLog.set_loadout(db, s.pilot(), u, "")
	await _start(id)
	print("four-ship: %s" % [_jets().map(func(e): return "%s %s" % [e.name, e.get("unit", "?")])])
	_hour(AIR)
	# Low over the flat Beersheba plain, heading north (the shots from 5 on keep the ground rushing by): put in the air
	# higher (a low start puts the AI jets on the ground: IafFlight.is_airborne_start), then down.
	await _in_air(900.0, 230.0, LOW_AT, NORTH)
	_hold_agl = LOW_AGL
	tv.set_ap_switch(0, 0)  # PITCH: A/P OFF, the stick holds the height
	var fa = tv.ai.flight_ai
	_menu(["to:0", "formation", "echelon_left"])
	_menu(["to:0", "formation", "m:spacing", "close_up"])
	_menu(["to:0", "formation", "m:spacing", "close_up"])  # again: tight (flight.rs CLOSE_STEPS)
	tv.ai.flight_low(LOW_AGL)  # the wingmen low with the lead (ai_flights.gd flight_low)
	await ground_streamed(tv, 30000, 10)
	if _any([5, 6, 7, 13]):  # the formation shots only: the others need no settled flight
		await fly(tv, 40.0)
		var settled := func() -> bool: return [2, 3, 4].all(func(i): return float(fa.state(i).slot_error) < 4.0)
		await _until(settled, 150.0)  # the wingmen in their slots
	print(
		(
			"four-ship slots: %s, Mach %.2f"
			% [
				[2, 3, 4].map(func(i): return snappedf(float(fa.state(i).slot_error), 0.1)),
				float(tv.flight.state().get("mach", 0.0))
			]
		)
	)
	var jets := _jets()
	var lead: Dictionary = tv.runtime.player_entity()
	# 7 first, the flight just settled in its slots: the four-ship from a camera ship off its right rear quarter, square
	# to the echelon's line and level with it (the sun's side: every jet lit), each jet clear of the next, the camera
	# ship easing forward.
	var wide := func() -> Array:
		var mid := Vector3.ZERO
		for e in jets:
			mid += _pos(e) / jets.size()
		var fr: Array = _flat(float(tv.flight.state().heading))
		# The camera ship overtaking the flight and climbing a little: the echelon turns in the picture.
		var eye: Vector3 = mid + fr[1] * 70.0 - fr[0] * (66.0 - _shot_t * 8.0) + Vector3(0, 0, 1.0 + _shot_t * 1.5)
		return [eye, mid, WIDE_FOV]
	await _film(7, wide)
	if _any([13]):
		await _low_pass()
	# 5: the Sufa (Kidon 1-2, behind the lead's left wing) from the camera ship ahead and above it, long lens: its
	# conformal tanks and dorsal spine, the desert rushing under it, the camera ship drifting back.
	var sufa: Dictionary = jets[1] if jets.size() > 1 else lead
	await _film(5, _ship.bind(sufa, Vector3(45.0, -14.0, 22.0), Vector3(-3.0, 0.0, 0.0), 17.0))
	# 6: the Barak, the lead, from its right rear quarter (the sun's side; the flight out of the picture to its left):
	# the two-seat canopy, the clean spine (no conformal tanks, no dorsal hump) and its tail number, 034.
	await _film(6, _ship.bind(lead, Vector3(-14.0, 30.0, 4.0), Vector3(1.0, 0.0, 0.0), 20.0))
	print("four-ship slots: %s" % [[2, 3, 4].map(func(i): return snappedf(float(fa.state(i).slot_error), 0.1))])
	_hold_agl = -1.0
	await _let_go()
	if _any([8]):
		await _refuel()
	if _any([9, 10, 11, 12, 14]):
		await _fight()


## The lead put in the air `agl` m above the ground here (or at the world point `at`) at `speed` m/s on `heading` deg,
## the flight in its slots.
func _in_air(agl: float, speed: float, at := Vector3.INF, heading := 0.0) -> void:
	var w: Vector3 = tv.player_world() if at == Vector3.INF else at
	var pos: Vector3 = tv.world_to_scene(Vector3(w.x, w.y, _ground(w) + agl))
	tv.frozen = false
	tv.fm_stopped = false
	tv.rig.position = pos
	var h := deg_to_rad(heading)
	var vel := Vector3(sin(h), 0.0, -cos(h)) * speed  # Godot's frame (x east, z south)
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
	check(tv.ai.flight_in_air(heading), "the flight in the air")
	for e in _jets():
		e.shield = true


func _jets() -> Array:
	return tv.ai._ai_members.map(func(mm): return mm[1])


## The camera ship: `off` (forward, right, up m) from the jet `e` in the lead's heading frame, moving by `drift` m a
## second through the shot.
func _ship(e: Dictionary, off: Vector3, drift: Vector3, fov: float) -> Array:
	# The player's jet where it is drawn (its entity is a frame ahead of the rig).
	var at: Vector3 = _pos(e)
	var fr: Array = _flat(float(tv.flight.state().heading))
	var o := off + drift * _shot_t
	var eye: Vector3 = at + fr[0] * o.x + fr[1] * o.y + Vector3(0, 0, o.z)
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
	await ground_streamed(tv, 30000, 10)
	var after := [-1]
	var each := func(i: int):
		if after[0] < 0 and _tk.in_contact():
			after[0] = i
			_ev("contact")
			if _stills != "":
				RenderingServer.frame_post_draw.connect(_still.bind(8), CONNECT_ONE_SHOT)
		return after[0] >= 0 and i - after[0] > int(4.5 * FPS)
	# From beside the Barak's left wing, a little low: the boom coming down into the receptacle behind the canopy, the
	# Re'em's belly above, the ground far below.
	# From the contact on, the camera ship eases forward and up (BOOM_DRIFT m a second): the boom and the tanker's
	# belly turn against the sky behind them.
	var beside := func() -> Array:
		var xf: Transform3D = tv.rig.global_transform
		var k: float = 0.0 if after[0] < 0 else _shot_t - after[0] / FPS
		var eye: Vector3 = xf * (BOOM_EYE + BOOM_DRIFT * k)
		return [Transform3D(Basis.looking_at(xf * BOOM_LOOK - eye, Vector3.UP), eye), 34.0]
	await _film(8, beside, each, -1.0, 1 << 30)
	check(_tk.in_contact(), "on the boom (%s)" % [_tk.said])
	_tk.test_player_state = null
	tv.runtime.entities.erase(_tk.ent.key)
	_tk.queue_free()
	tv.tanker = null
	_tk = null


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


## Shots 9 to 12: a MiG-29A put ahead of the Barak for each shot (its first seconds straight: the AI jet starts level
## on the jet's heading): the lock and the Python 5, the break with flares, the gun.
func _fight() -> void:
	seed(7)  # the strikes' and the break-ups' random draws: the same film every run
	await _in_air(2500.0, 230.0, Vector3.INF, NORTH)
	await fly(tv, 3.0)
	var w = tv.weapons
	_tap(KEY_A, true)  # Shift + A, the master arm
	w.safety_off = true
	# The gun for the lock (its sight boxes the radar's target; the Python 5's would show the break X this close).
	await _select_aa(func(): return w.stores.cur == GUN_STATION)
	check(w.stores.cur == GUN_STATION, "the gun selected for the lock")
	_tap(KEY_Q)  # the radar on
	await fly(tv, 2.0)
	# 9: the cockpit, a MiG 200 m ahead and a little below the boresight, inside the HUD: bugged and locked during the
	# shot.
	var mig := _mig_ahead(200.0, -8.0)
	if mig.is_empty():
		check(false, "a MiG-29A ahead")
		return
	_view(true)
	_zoom0 = tv.cockpit.zoom
	_hud_lens()
	var locked := [false]
	var k9 := _kin_take(mig)
	var off9 := [0.0]
	var lock := func(i: int):
		_sway(i)
		var pr := _prog(JINK_9, i / FPS)
		_kin_step(k9, _bank(k9, pr[0]), pr[1])
		_kin_put(mig, k9)
		off9[0] = maxf(off9[0], _off_nose(mig))
		if i % 6 == 0:
			print("KIN 9 %d off %.1f deg g %.1f" % [i, _off_nose(mig), k9.g])
		if not locked[0] and w.radar.has_lock():
			locked[0] = true
			_ev("lock")
		if i == 20:
			_tap(KEY_ENTER)
		if i == 40 and not w.radar.has_lock():
			_tap(KEY_SLASH)
		if i == 60 and not w.radar.has_lock():
			w.radar.lock_key(String(mig.key))
		return false
	await _film(9, Callable(), lock)
	print("lock: %s" % w.radar.locked().get("key", "none"))
	print("KIN 9 MiG: peak %.1f g, roll %.0f deg/s, off the nose at most %.1f deg" % [k9.peak_g, k9.peak_roll, off9[0]])
	# The Python 5's shot at a second MiG KILL_AT m ahead (the first is inside its minimum range), 20 km on.
	var fr: Array = _flat(float(tv.flight.state().heading))
	await _in_air(KILL_AGL, 230.0, tv.player_world() + fr[0] * 20000.0, NORTH)
	_view(false)
	await fly(tv, 1.0)
	mig = _mig_ahead(KILL_AT, KILL_UP)
	await _select_aa(func(): return w.stores.current_name() == "PYTH-5")
	check(w.stores.current_name() == "PYTH-5", "the Python 5 selected")
	await fly(tv, 0.5)
	w.radar.lock_key(String(mig.key))
	_tap(KEY_M, true)  # Shift + M: uncage
	await fly(tv, 0.3)
	# 10: the launch from a camera ship off the launching rail's side and behind the Barak (the trigger pulled in the
	# shot: the missile seen coming off the rail); KILL_SWITCH m short of the MiG the picture jumps ("abeam", a cut of
	# its own) to a camera ship flying ahead of the MiG on its sun's side and below it, looking back at it against the
	# sky (the missile closing in over its shoulder), flying on from the hit (KILL_RECEDE). The MiG is shielded (the
	# director flies it): the director makes its end at the hit (_break_up, the game's own kill effects).
	mig.shield = true
	var before: int = w.missiles.size()
	var mis := [null]
	var abeam := [Vector3.INF]
	var dead := [Vector3.INF]
	var dead_t := [0.0]
	var h0 := deg_to_rad(float(tv.flight.state().heading))
	var fwd0 := Vector3(sin(h0), cos(h0), 0.0)
	var right0 := Vector3(cos(h0), -sin(h0), 0.0)
	var to := _to_sun()
	var sun_side := signf(Vector3(to.x, to.y, 0).dot(right0))
	# The MiG breaking toward the sun (the kill camera's side) as the missile comes off the rail; the kill camera's frame
	# the missile's way (flat; the MiG's before the launch), held from the hit on: the camera ship ahead of the MiG on
	# the missile's line, the missile closing in over the MiG's shoulder as it turns across the line.
	var k10 := _kin_take(mig)
	var mfr := [fwd0, right0]
	var trail := func() -> Array:
		var tp: Vector3 = _pos(mig) if dead[0] == Vector3.INF else dead[0]
		if dead[0] == Vector3.INF:
			var fl := Vector3(k10.f.x, -k10.f.z, 0.0).normalized()
			if mis[0] != null and not mis[0].ended:
				var mv: Vector3 = mis[0].velocity(w.now)
				fl = Vector3(mv.x, mv.y, 0.0).normalized()
			mfr[0] = fl
			mfr[1] = Vector3(fl.y, -fl.x, 0.0)
		var mf: Vector3 = mfr[0]
		var mr: Vector3 = mfr[1]
		var m = mis[0]
		if m != null and abeam[0] == Vector3.INF:
			var mp: Vector3 = _locw(m.last_pos if m.ended else m.position(w.now))
			if m.ended or (tp - mp).length() < KILL_SWITCH:
				abeam[0] = KILL_OFF  # the kill camera from here on
				_ev("abeam")
		if abeam[0] != Vector3.INF:
			# Flying with the MiG (its offset fixed in its heading's frame) until the hit, then flying on (KILL_RECEDE).
			var eye: Vector3 = tp + mf * KILL_OFF.y + mr * sun_side * KILL_OFF.x + Vector3(0, 0, KILL_OFF.z)
			var fov := KILL_FOV
			if dead[0] != Vector3.INF:
				eye += mf * k10.v * KILL_RECEDE * (_shot_t - dead_t[0])
				fov = lerpf(KILL_FOV, KILL_FOV_HIT, ease(minf((_shot_t - dead_t[0]) / KILL_ZOOM, 1.0), 0.4))
			return [eye, tp - mf * KILL_LEAD + Vector3(0, 0, KILL_AIM), fov]
		var j: Vector3 = _me()
		var e: Vector3 = j - fwd0 * LAUNCH_OFF.y + right0 * RAIL_SIDE * LAUNCH_OFF.x + Vector3(0, 0, LAUNCH_OFF.z)
		return [e, j + fwd0 * 12.0 + right0 * RAIL_SIDE * 2.0, LAUNCH_FOV]
	# The trigger pulled LAUNCH_AT frames into the shot; the missile taken out of the game a frame before it arrives, the
	# MiG's end (_break_up) made in its place (also when its fuze ended it first).
	var shot := func(i: int):
		if dead[0] == Vector3.INF:
			var pr := _prog(BREAK_10, i / FPS)
			_kin_step(k10, _bank(k10, pr[0] * sun_side), pr[1])
			_kin_put(mig, k10)
			if (
				i >= MIG_FLARE_AT
				and (i - MIG_FLARE_AT) % MIG_FLARE_EVERY == 0
				and i < MIG_FLARE_AT + MIG_FLARE_EVERY * MIG_FLARES
			):
				_ev("mflare")
				_kin_flares(k10)
		if i == LAUNCH_AT:
			_key(KEY_SPACE, true)
		if mis[0] == null and w.missiles.size() > before:
			mis[0] = w.missiles.back()
			_key(KEY_SPACE, false)
			_ev("launch")
			var rel: Vector3 = mis[0].position(w.now) - tv.player_world()
			print("python 5 off the rail: %.1f m right, %.1f m ahead" % [rel.dot(right0), rel.dot(fwd0)])
		var m = mis[0]
		if m == null or dead[0] != Vector3.INF:
			return false
		var tp: Vector3 = tv.runtime._world_of(mig)
		var close: bool = (tp - m.position(w.now)).length() < m.velocity(w.now).length() / FPS * 1.5
		if m.ended or close:
			var miss: float = (tp - m.position(w.now)).length()
			print(
				(
					"KIN 10 the hit: %s, missile %.1f m from the MiG; MiG peak %.1f g, roll %.0f deg/s"
					% ["fuze" if m.ended else "close", miss, k10.peak_g, k10.peak_roll]
				)
			)
			dead[0] = _pos(mig)
			dead_t[0] = _shot_t
			if not m.ended:
				w.missiles.erase(m)
				w.semi_active.erase(m)
				w._missile_remove(m, m.get_meta("owner", {}))
			_ev("kill")
			_break_up(mig)
		return false
	# The MiG's flares as lights only (their smoke, laid each frame, read as stair-stepped bars in the kill camera's long
	# lens): decoy_fx.gd draws them through a stand-in for missile_fx.gd that keeps the light and drops the smoke; the
	# missile's own smoke stays.
	if w.decoy_fx == null:
		w._update_decoys()  # made on its first frame
	var dfx = w.decoy_fx
	var smoke = null
	if dfx != null and tv.effects.gpu != null:
		smoke = tv.effects.gpu.missiles
		dfx._smoke = FlareLights.new(smoke)
	_view(false)
	await _film(10, trail, shot)
	if dfx != null and smoke != null:
		dfx._smoke.free()
		dfx._smoke = smoke
	_key(KEY_SPACE, false)
	check(mis[0] != null or not _any([10]), "the Python 5 away")
	# 11: a hard break left with flares, the Barak flown by the director (_kin_me): a snap roll to BREAK_BANK and a
	# BREAK_G pull, the flares from the dispensers as it pulls, their smoke trails (missile_fx.gd) falling away behind it.
	_view(false)
	tv.throttle = 1.0
	tv._throttle_event()
	var k11 := _kin_me()
	k11.roll_max = BREAK_ROLL
	k11.roll_acc = BREAK_ROLL_ACC
	k11.onset = BREAK_ONSET
	var jumped := [false]
	var brk := func(i: int):
		if i < BREAK_AT:
			_kin_step(k11, _bank(k11, 0.0), 1.0)
		else:
			_kin_step(k11, _bank(k11, -BREAK_BANK), BREAK_G)
		_kin_put_me(k11)
		if i >= FLARES_AT and (i - FLARES_AT) % FLARE_EVERY == 0 and i < FLARES_AT + FLARE_EVERY * FLARES:
			if i == FLARES_AT:
				_ev("flares")
				_ev("abeam")
				jumped[0] = true
			_kin_flares(k11, "barak")
		if i % 6 == 0:
			print("KIN 11 %d Barak %.1f g, roll %.0f deg/s" % [i, k11.g, rad_to_deg(k11.roll)])
		return false
	# The roll and the pull from the chase (BRK_CHASE): behind the jet and off the inside of the turn, flying straight on,
	# its aim lagging; at the flares the picture jumps to the camera ship above and behind the jet, inside the turn
	# (BRK_CAM): the flares peeling away behind it and outside the turn in the plane of the picture (from behind, a
	# flare falling back toward the lens stood still beside the jet; from the side its smoke drew straight lines).
	var fl := Vector3(k11.f.x, -k11.f.z, 0.0).normalized()
	var rt := Vector3(fl.y, -fl.x, 0.0)
	var j0: Vector3 = _me()
	var v0 := k11.v
	var aim := [Vector3.INF, -1.0]  # the chase's lagging aim (from its eye) and the shot time it was last stepped at
	var side := func() -> Array:
		var j: Vector3 = _me()
		if jumped[0]:
			var eye: Vector3 = j + rt * BRK_CAM.x - fl * BRK_CAM.y + Vector3(0, 0, BRK_CAM.z)
			return [eye, j + rt * BRK_AIM.x - fl * BRK_AIM.y, BRK_FOV]
		var e: Vector3 = j0 + fl * (v0 * _shot_t - BRK_CHASE.y) + rt * BRK_CHASE.x + Vector3(0, 0, BRK_CHASE.z)
		if aim[0] == Vector3.INF:
			aim[0] = j - e
		elif _shot_t != aim[1]:
			aim[0] += (j - e - aim[0]) * minf(1.0, 1.0 / (FPS * BRK_LAG))
		aim[1] = _shot_t
		return [e, e + aim[0], BRK_CHASE_FOV]
	# The wingtips' streamers (vapour_fx.gd) and trails.gd's thin flare ribbons hidden for the shot: they drew straight
	# bright lines hundreds of metres long across the picture.
	if tv.trails != null:  # null with Smoke trails off
		tv.trails.visible = false
	if tv.effects.gpu != null:
		tv.effects.gpu.vapour.visible = false
	# The wingmen, following the break, hidden (_pre_draw): they crossed the picture.
	_hidden = _jets().filter(func(e): return not e.player)
	await _film(11, side, brk)
	for e in _hidden:
		if e.get("node") != null:
			e.node.visible = true
	_hidden = []
	print("KIN 11 Barak peak %.1f g, roll %.0f deg/s" % [k11.peak_g, k11.peak_roll])
	if tv.trails != null:
		tv.trails.visible = true
	if tv.effects.gpu != null:
		tv.effects.gpu.vapour.visible = true
	w.scripted_vel = null
	tv.fm_stopped = false
	await _let_go()
	# 12: the gun selected, a second MiG in the gun sight GUN_AT m ahead, a burst (20 km on: clear of shot 11's flares).
	fr = _flat(float(tv.flight.state().heading))
	await _in_air(2500.0, 230.0, tv.player_world() + fr[0] * 20000.0, NORTH)
	await _select_aa(func(): return w.stores.cur == GUN_STATION)
	check(w.stores.cur == GUN_STATION, "the gun selected (%s)" % w.stores.current_name())
	await fly(tv, 1.0)
	mig = _mig_ahead(GUN_AT, GUN_UP)
	_view(false)
	# Shielded, as the missile's MiG (_break_up): the rounds' strikes sparkling on it over the last frames before its
	# end, GUN_KILL frames into the burst. The MiG breaks hard and jinks in its turn (BREAK_12); the Barak, flown by the
	# director too (_kin_me), rolls and pulls after it, its nose on the gun's lead (_chase): the rounds stream to the MiG.
	mig.shield = true
	var tof := ceili(GUN_AT / ROUND_SPEED * FPS) + 1
	var k12 := _kin_take(mig)
	var me := _kin_me()
	var hit := [false]
	var burst := func(i: int):
		if not hit[0]:
			var pr := _prog(BREAK_12, i / FPS)
			_kin_step(k12, _bank(k12, pr[0]), pr[1])
			_kin_put(mig, k12)
			var ch := _chase(me, k12)
			_kin_step(me, ch[0], ch[1])
			if i % 6 == 0:
				print("KIN 12 %d off %.1f deg, Barak %.1f g, MiG %.1f g" % [i, _off_nose(mig), me.g, k12.g])
		else:
			_kin_step(me, me.u, 6.0)  # the Barak pulls up over the wreck
		_kin_put_me(me)
		if i == 30:
			_ev("gun")
			w.gun_trigger()
		if i >= 30 + GUN_KILL + tof - GUN_STRIKES and i < 30 + GUN_KILL + tof and tv.effects.gpu != null:
			# The rounds' strikes: the game's small fires (a round's strike, gpu_fx.gd fireball), on the MiG.
			var p: Vector3 = tv._entity_scene_pos(mig)
			var at := p + Vector3(randf_range(-4, 4), randf_range(-0.5, 0.5), randf_range(-3, 3))
			tv.effects.gpu.fireball(at, GUN_STRIKE_M)
		if i == 30 + GUN_KILL + tof:
			hit[0] = true
			print(
				(
					"KIN 12 the kill %.1f deg off the nose; MiG peak %.1f g, roll %.0f deg/s; Barak peak %.1f g, roll %.0f deg/s"
					% [_off_nose(mig), k12.peak_g, k12.peak_roll, me.peak_g, me.peak_roll]
				)
			)
			_ev("abeam")
			_ev("kill")
			_break_up(mig)
		if i == 30 + GUN_BURST:
			w.gun_stop()
		return false
	# The burst from off the Barak's left side and ahead of it (GUN_SIDE), rolling with the jet, the rounds streaming
	# past the lens toward the MiG ahead; at the hit the picture jumps ("abeam", a cut of its own) to a camera ahead of
	# the MiG looking back, flying on from there (GUN_RECEDE): the break-up, the Barak pulling up over it.
	var last := [_pos(mig)]
	var held := [Vector3.INF]
	var held_t := [0.0]
	var held_f := [Vector3.ZERO]
	var shoulder := func() -> Array:
		if tv.runtime.entities.has(mig.key):
			last[0] = _pos(mig)
			var eye: Vector3 = me.p + me.f.cross(me.u) * GUN_SIDE.x + me.f * GUN_SIDE.y + me.u * GUN_SIDE.z
			var at: Vector3 = tv.to_global(tv._entity_scene_pos(mig))
			var e3: Vector3 = tv.to_global(eye)
			# Rolled half the Barak's bank: the turn reads, the horizon never stands on end.
			return [Transform3D(Basis.looking_at(at - e3, (me.u + Vector3.UP).normalized()), e3), GUN_SIDE_FOV]
		if held[0] == Vector3.INF:
			var f2: Array = _flat(rad_to_deg(atan2(me.f.x, -me.f.z)))
			held[0] = last[0] + f2[0] * GUN_CAM.y + f2[1] * GUN_CAM.x + Vector3(0, 0, GUN_CAM.z)
			held_t[0] = _shot_t
			held_f[0] = f2[0]
		# Flying on from the hit (GUN_RECEDE), looking back at it.
		return [held[0] + held_f[0] * k12.v * GUN_RECEDE * (_shot_t - held_t[0]), last[0], GUN_FOV]
	_rounds_end = mig
	# The game's own strikes (player_weapons.gd _gun_detonate: a 4 m fire and smoke puff per round where it struck) off
	# for the shot: left in the air as the MiG flew on, their smoke merged into one brown cloud the camera ship closed
	# on, read as flak. The strikes drawn are the director's, on the MiG (above).
	var det: Callable = w.gun.detonate
	w.gun.detonate = func(_r, _p, _c, _h): pass
	var tmat: ShaderMaterial = w.get_script()._tracer_mat
	var px0 = tmat.get_shader_parameter("px") if tmat != null else null
	if tmat != null:
		tmat.set_shader_parameter("px", GUN_TRACER_PX)
	await _film(12, shoulder, burst)
	if tmat != null:
		tmat.set_shader_parameter("px", 2.4 if px0 == null else px0)
	w.gun.detonate = det
	_rounds_end = {}
	w.gun_stop()
	w.scripted_vel = null
	tv.fm_stopped = false
	await _let_go()
	_view(false)
	if _any([14]):
		await _night()


## Shot 14: night over Beersheba through the Barak's goggles (the F-16s' NVG, modern-iaf/docs/cockpit.md §5.5; the
## lighting panel at NVIS, as _nvg_shot.gd): the head turned to Kidon 1-2 off the left wing (followed through the shot),
## the city's lights below. Filmed last (the hour leaks into nothing after it).
func _night() -> void:
	await _in_air(NIGHT_AGL, 230.0, NIGHT_AT, NORTH)
	_hour(NIGHT_HOUR)
	# The flight in its slots first (echelon left, close: _four_ship's formation), the wingman beside the canopy.
	var fa = tv.ai.flight_ai
	_menu(["to:0", "formation", "echelon_left"])
	_menu(["to:0", "formation", "m:spacing", "close_up"])
	await _until(func() -> bool: return float(fa.state(2).slot_error) < 3.0, 150.0)
	await _until(func() -> bool: return tv.player_world().y > NIGHT_PAST - 230.0 * NIGHT_SETTLE, 300.0)
	_view(true)
	tv.cockpit.zoom = _zoom0
	var sws: Array = tv.cockpit_3d.clickable._controls.filter(func(e): return e[0].name == "mms-switch")
	check(not sws.is_empty(), "the lighting panel's NVIS switch")
	if not sws.is_empty():
		tv.cockpit_3d.clickable.put(sws[0][1], 1.0)
	tv._command([303, 0, 0])  # the goggles down
	# A lens wider than the cockpit's widest (cockpit.gd focal_3d): the goggles' round field, centred
	# VIEW_3D_LOOK_DOWN_DEG above the view's centre, whole in the picture with NIGHT_MARGIN px above it.
	var c = tv.cockpit
	var half: float = c.get_viewport_rect().size.y / 2.0 - NIGHT_MARGIN
	var tf := tan(deg_to_rad(c.goggles.field_deg() / 2.0))
	c.focal_3d = half / (tan(deg_to_rad(c.VIEW_3D_LOOK_DOWN_DEG)) + tf)
	await fly(tv, NIGHT_SETTLE)  # the scenery's lights, the exposure, the "Goggles down" note gone
	var jets := _jets().filter(func(e): return not e.player)
	var wing: Dictionary = jets[0] if not jets.is_empty() else {}
	var look := func(i: int):
		if wing.is_empty():
			return false
		var rel: Vector3 = tv.rig.global_basis.inverse() * (tv._entity_scene_pos(wing) - tv.rig.position)
		var yaw := atan2(rel.x, -rel.z) + deg_to_rad(NIGHT_YAW_OFF)
		var pitch := atan2(rel.y, Vector2(rel.x, rel.z).length()) + deg_to_rad(12.0 + NIGHT_PITCH_OFF)
		tv.views.set_head(Vector2(yaw, pitch))
		if i % 15 == 0:
			print(
				(
					"KIN 14 %d wingman %s at %s m (body), head %.1f %.1f deg"
					% [i, wing.get("name", "?"), rel.snapped(Vector3.ONE * 0.1), rad_to_deg(yaw), rad_to_deg(pitch)]
				)
			)
		return false
	await _film(14, Callable(), look)
	tv.cockpit.focal_3d = 0.0


## A shot-down jet's end, as the game draws it (the approved weapon effects, A148): the fatal hit's fireball
## (terrain_view.gd _fatal_hit_effect) and its class explosion (_class_explosion: an aircraft in the air, 0x407a: the
## flash, a second fireball, the airframe shattered into its own polygons, the largest pieces trailing dark smoke and
## burning, SFX_AIRCRAFT_EXPLODED), the jet taken out of the world (its entity: the radar drops it, as the tanker's end
## in _refuel). The game's own fall (the whole jet going down) is left out: it would jitter in the long lenses.
func _break_up(e: Dictionary) -> void:
	tv._fatal_hit_effect(e)
	tv._class_explosion(e)
	if e.node != null:
		e.node.visible = false
	tv.runtime.entities.erase(e.key)


## ']' through the air-to-air stores until `cond` holds for the one selected.
func _select_aa(cond: Callable) -> void:
	for i in 8:
		if cond.call():
			return
		_tap(KEY_BRACKETRIGHT)
		await frames(2)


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


# --- The jets the director flies: the MiG's escape, the Barak's chase ----------------------------------------------


## A stand-in for missile_fx.gd in decoy_fx.gd: the flares' white-hot lights, no smoke.
class FlareLights:
	extends Node3D
	var fx: Node3D

	func _init(real: Node3D) -> void:
		fx = real

	func flare_head() -> Node3D:
		return fx.flare_head()

	func point(_dc: Dictionary, _p: Vector3, _flare: bool) -> void:
		pass


## A jet flown by the director: its pose in the scene frame (Godot's axes, m: the jets' own frame, no float32 rounding
## of the world's), stepped each film frame (_kin_step).
class Kin:
	var p := Vector3.ZERO
	var f := Vector3.FORWARD  # the nose (unit)
	var u := Vector3.UP  # the lift's way (unit, square to the nose)
	var v := 230.0  # m/s
	var g := 1.0  # the load factor
	var roll := 0.0  # rad/s
	var roll_max := KIN_ROLL  # its full roll rate (rad/s), roll acceleration (rad/s²) and g onset (g/s)
	var roll_acc := KIN_ROLL_ACC
	var onset := KIN_ONSET
	var a := Vector3.ZERO  # the last step's acceleration, m/s²
	var peak_g := 1.0
	var peak_roll := 0.0  # deg/s
	var pilot = null  # a MiG's AI record, taken out of the AI's loop
	var los := Vector3.ZERO  # the chase's last line to the lead (_chase)


## A step of a director's jet: rolled toward `lift` (the lift's wanted way) at a fighter's roll rate and roll
## acceleration (the roll slowing onto the wanted bank: no overshoot), the load factor toward `g_cmd` at a limited onset
## (pulled once the lift is within 60° of its way, as a pilot rolls first), the path bent by the lift and gravity, the
## speed changed by gravity along it.
func _kin_step(k: Kin, lift: Vector3, g_cmd: float) -> void:
	var dt := 1.0 / FPS
	var l := lift - k.f * lift.dot(k.f)
	if l.length() > 1e-4:
		l = l.normalized()
		var ang := atan2(k.u.cross(l).dot(k.f), k.u.dot(l))
		var want := signf(ang) * minf(k.roll_max, minf(sqrt(2.0 * k.roll_acc * absf(ang)), absf(ang) * 10.0))
		k.roll = move_toward(k.roll, want, k.roll_acc * dt)
		if absf(ang) > PI / 3.0:
			g_cmd = minf(g_cmd, 1.5)
	k.u = k.u.rotated(k.f, k.roll * dt)
	k.g = move_toward(k.g, g_cmd, k.onset * dt)
	k.a = k.u * k.g * KIN_G + Vector3(0, -KIN_G, 0)
	k.v += k.a.dot(k.f) * dt
	k.f = (k.f + (k.a - k.f * k.a.dot(k.f)) / k.v * dt).normalized()
	k.u = (k.u - k.f * k.u.dot(k.f)).normalized()
	k.p += k.f * k.v * dt
	k.peak_g = maxf(k.peak_g, k.g)
	k.peak_roll = maxf(k.peak_roll, rad_to_deg(absf(k.roll)))


## The lift's way at `deg` of bank (right positive) about the jet's nose.
func _bank(k: Kin, deg: float) -> Vector3:
	var lu := (Vector3.UP - k.f * k.f.y).normalized()
	return lu.rotated(k.f, deg_to_rad(deg))


## A manoeuvre's [bank deg, g] at `t` s: its last row [from s, bank, g] begun by then.
func _prog(rows: Array, t: float) -> Array:
	var r: Array = rows[0]
	for x in rows:
		if t >= x[0]:
			r = x
	return [r[1], r[2]]


## A MiG flown by the director from now: taken out of the AI's loop (ai_flights.gd _fly would put it back on its
## flight model's path), on the Barak's heading at its speed.
func _kin_take(e: Dictionary) -> Kin:
	var k := Kin.new()
	for p in tv.ai.pilots:
		if p.ent == e:
			k.pilot = p
	if k.pilot != null:
		tv.ai.pilots.erase(k.pilot)
	var h := deg_to_rad(float(tv.flight.state().heading))
	k.p = tv.world_to_scene(tv.runtime._world_of(e))
	k.f = Vector3(sin(h), 0.0, -cos(h))
	k.v = Vector3(tv.flight.state().velocity).length()
	return k


## The director's MiG `k` written into its entity (what the radar, the missile and the kill read) and its model.
func _kin_put(e: Dictionary, k: Kin) -> void:
	if not tv.runtime.entities.has(e.key) or int(e.get("state", 1)) >= 3:
		return
	var w: Vector3 = tv.scene_to_world(k.p)
	e.world = w
	e.alt = w.z
	e.vel = _wdir(k.f * k.v)
	e.heading = fposmod(rad_to_deg(atan2(k.f.x, -k.f.z)), 360.0)
	placed(e)
	var n: Node3D = e.get("node")
	if n != null:
		n.position = k.p
		n.basis = Basis(k.f.cross(k.u), k.u, -k.f).scaled(n.scale)


## The Barak flown by the director from now (the gun shot's chase): its flight model stopped, its rig and the weapons'
## own velocity (player_weapons.gd own, scripted_vel) written by _kin_put_me.
func _kin_me() -> Kin:
	var k := Kin.new()
	var st: Dictionary = tv.flight.state()
	k.p = tv.rig.position
	k.f = -tv.rig.basis.z.normalized()
	k.u = tv.rig.basis.y.normalized()
	k.v = Vector3(st.velocity).length()
	tv.fm_stopped = true
	return k


func _kin_put_me(k: Kin) -> void:
	tv.rig.position = k.p
	tv.rig.basis = Basis(k.f.cross(k.u), k.u, -k.f)
	tv.weapons.scripted_vel = _wdir(k.f * k.v)


## The Barak's lift and load factor toward the gun's lead on the MiG `m`: its place when the rounds get there (their
## time of flight at the M61's muzzle speed), the line to it turning at its own rate fed forward (as a pilot tracks:
## the nose kept turning with the line), the angle left closed in about 1 / KIN_KP s, gravity held; at most 9 g.
func _chase(me: Kin, m: Kin) -> Array:
	var d := m.p - me.p
	var tof := d.length() / ROUND_SPEED
	var to := (m.p + m.f * m.v * tof + m.a * (0.5 * tof * tof) - me.p).normalized()
	var turn := Vector3.ZERO if me.los == Vector3.ZERO else (to - me.los) * FPS
	me.los = to
	var lift := Vector3(0, KIN_G, 0) + turn * me.v + (to - me.f * to.dot(me.f)) * me.v * KIN_KP
	lift -= me.f * lift.dot(me.f)
	return [lift, clampf(lift.length() / KIN_G, 1.0, 9.0)]


## A pair of flares from under the tail of a director's jet `k` (the game's decoys, released under keys no missile is
## fired at: the Python 5 keeps the MiG); `who` names the jet's pools. The Barak's own dispense (player_weapons.gd)
## releases them at the jet's origin, its station data having no dispenser point: from the break camera they lit up
## over the wing root.
func _kin_flares(k: Kin, who := "mig") -> void:
	var w = tv.weapons
	var r := k.f.cross(k.u)
	var o := {
		"pos": tv.scene_to_world(k.p), "vel": _wdir(k.f * k.v), "fwd": _wdir(k.f), "up": _wdir(k.u), "right": _wdir(r)
	}
	for s in [-1, 1]:
		var at: Vector3 = tv.scene_to_world(k.p - k.f * 6.0 + r * (1.2 * s) - k.u * 0.6)
		w.release_decoy(w.Stores.FLARE, at, o, "promo-%s-%d" % [who, s], false, k.g)


## A scene-frame direction in the world frame (east, north, up).
func _wdir(d: Vector3) -> Vector3:
	return Vector3(d.x, -d.z, d.y)


## The angle (deg) between the player's nose and the line to `e`.
func _off_nose(e: Dictionary) -> float:
	var to: Vector3 = (tv._entity_scene_pos(e) - tv.rig.position).normalized()
	return rad_to_deg(acos(clampf(to.dot(-tv.rig.global_basis.z.normalized()), -1.0, 1.0)))


## Shot 13: the four-ship low over the desert coming at the camera, LOW_CAM_UP m up, LOW_SIDE m beside its track on the
## sun's side, panning as the flight passes, the lens just wide enough for the flight (long while it is far).
func _low_pass() -> void:
	var lead: Dictionary = tv.runtime.player_entity()
	var me: Vector3 = _me()
	print(
		(
			"low pass: %.0f m above the ground, the jets %s m off"
			% [me.z - _gnd(me), _jets().map(func(e): return roundi((_pos(e) - me).length()))]
		)
	)
	var fr: Array = _flat(float(tv.flight.state().heading))
	var v: float = Vector3(tv.flight.state().velocity).length()
	var cam: Vector3 = me + fr[0] * (v * 4.5) + fr[1] * LOW_SIDE
	cam.z = _gnd(cam) + LOW_CAM_UP
	var jets: Array = _jets() + [lead]
	var best := [INF, false]
	var look := func() -> Array:
		var mid := Vector3.ZERO
		for e in jets:
			mid += _pos(e) / jets.size()
		var dist: float = (mid - cam).length()
		var to_mid: Vector3 = (mid - cam).normalized()
		var ang := atan(8.0 / dist)  # the flight's half-width seen from the camera (at least a jet's)
		for e in jets:
			ang = maxf(ang, to_mid.angle_to((_pos(e) - cam).normalized()))
		if dist < best[0]:
			best[0] = dist
		elif not best[1]:
			best[1] = true  # the closest point passed
			_ev("pass")
		# The lens just wide enough for the flight (long while it is far, the jets filling it; the lens's angle is
		# the height's), the flight in the picture's middle.
		var fov := clampf(rad_to_deg(2.0 * ang / 0.65) * 9.0 / 16.0, 2.0, 60.0)  # the flight 65 % of the width
		return [cam, mid, fov]
	await _film(13, look)


# --- The Adir at sunset --------------------------------------------------------------------------------------------


## Shots 15 and 16: the Adir over Beersheba heading west into the setting sun (its elevation SUN_DEG), the camera on
## the sun's side so the low sun lights the jet gold against the darkening eastern sky. 15, behind the title card: the
## jet low in the picture, the camera ship sliding slowly aft; 16, the closing shot: the camera swinging from its
## front quarter round to abeam, a little below it, the sky behind.
func _sunset() -> void:
	var s := settings()
	# The area the home base: Scramble places no fight (free_combat.gd), so no site fires a missile across the picture.
	var fc := {"flight": 1, "area": "Nevatim", "home": "Nevatim", "seed": 7, "start": "air"}
	var id := sim_mission("nevatim_free")
	_fly.prepare_free(id, fc)
	s.free_combat = fc
	s.particle_effects = false  # no wingtip streamers (vapour_fx.gd) trailing past the camera
	await _start(id)
	# The hour the sun stands SUN_DEG above the horizon on the mission's date.
	var h := 15.5
	while h < 19.0:
		_hour(h)
		await frames(2)
		if rad_to_deg(asin(_to_sun().z)) < SUN_DEG:
			break
		h += 0.05
	print("sunset: %.2f h, the sun %.1f deg up" % [h, rad_to_deg(asin(_to_sun().z))])
	var pos: Vector3 = tv.world_to_scene(SUNSET_AT)
	tv.rig.position = pos
	var vel := Vector3(-200.0, 0, 0)  # west, Godot's frame
	tv.flight.start(s.own_dir(), tv.player.fm_section, pos, Vector3(0, 0, 270.0), vel, airborne_flags())
	tv.gear_down = false
	tv.throttle = 0.7
	tv._throttle_event()
	tv._command([292, 0, 1])
	tv._command([292, 0, 1])
	tv._command([292, 1, 1])
	await ground_streamed(tv, 30000, 20)
	await fly(tv, 8.0)
	var to := _to_sun()
	var sun_flat := Vector3(to.x, to.y, 0).normalized()
	# 15: from the front quarter on the sun's side, a little below, a long lens: the jet lit by the low sun in the
	# picture's lower part, the horizon and the cloud tops under it, the dusk sky above it for the title, the camera
	# ship sliding slowly aft.
	var card := func() -> Array:
		var j: Vector3 = _me()
		var fr: Array = _flat(float(tv.flight.state().heading))
		var side := signf(sun_flat.dot(fr[1]))
		var a: float = 0.9 + _shot_t * 0.025
		var eye: Vector3 = j + (fr[0] * cos(a) + fr[1] * side * sin(a)) * CARD_DIST + Vector3(0, 0, -CARD_BELOW)
		return [eye, j + Vector3(0, 0, CARD_AIM), CARD_FOV]
	var t0 := func(i: int):
		if i == 0:
			_ev("title")
		return false
	await _film(15, card, t0)
	var orbit := func() -> Array:
		var j: Vector3 = _me()
		var fr: Array = _flat(float(tv.flight.state().heading))
		var side := signf(sun_flat.dot(fr[1]))  # the sun's side
		var a: float = 0.1 + _shot_t * 0.22  # from the front quarter round toward abeam
		var eye: Vector3 = j + fr[0] * 34.0 * cos(a) + fr[1] * side * 34.0 * sin(a) + Vector3(0, 0, -4.0)
		return [eye, j + Vector3(0, 0, 1.0), 36.0]
	var go := func(i: int):
		if i == 0:
			_ev("button")
		return false
	await _film(16, orbit, go)
