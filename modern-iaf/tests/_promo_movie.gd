# Dev helper (not run by tools/test.sh): the shots of Modern IAF's promotional short (the three playable jets: the
# Adir, the Sufa and the Barak; in the style of air-force and makers' commercials) from a scripted camera director,
# for Godot's movie writer. Each shot prints "SEG <n> <first frame> <last frame>" (process frames from the start: the
# movie's frames) to cut its clip from; between shots the picture is black (the loads, the waits). The shots by
# their number in the film:
#   1 the Adir's nose and canopy, long lens, dawn (on Nevatim's runway, Scramble's runway start), engine spooling up;
#   2 the Adir in silhouette against the sunrise, from low on the runway;
#   3 the Adir's cockpit on the runway, the panoramic display lit, the head panning from the canopy's frame to it;
#   4 the Adir's take-off roll from the runway's edge, afterburner;
#   5 / 6 the Sufa from ahead and above / the Barak from ahead-right in the four-ship, long lens from a camera ship
#     (ramon_four_ship in tight echelon left: Kidon 1-1 the Barak flown, 1-2 a Sufa, 1-3 the Adir, 1-4 a Sufa; in
#     memory only);
#   7 the four-ship, the camera pulling back low over the Negev;
#   8 the Re'em's boom latched in the Barak's receptacle, from beside the jet (held on its station, as
#     _refuel_shot.gd);
#   9 the HUD's radar lock on a MiG-29A ahead (the gun selected); 10 the Python 5 off the rail at a second MiG, the
#     camera trailing it, then the hit from abeam; 11 a hard break with flares, from beside the wingtip; 12 the gun on
#     a MiG-29A, a burst; 13 the four-ship's low pass, from the ground beside its track;
#   15 the Adir climbing into the sun (the title card over it: the game's two lockups, branding/bar_*_dark.png);
#   16 the Adir at sunset.
# The air shots from 5 to 13 are in the low sun of the morning (AIR); the speech bus is muted (the cut lays the same
# game calls over the picture, ducking the engine under them). Each key moment prints "EV <kind> <frame>" for the cut.
# PROMO_SHOTS=1,2,... films those only (default all); PROMO_STILLS=<dir> also saves three frames of each shot
# (<n>_<frame>.png; shot 8: its contact). A real render, one at a time:
#   flock ~/.cache/iaf-gpu-bench.lock tools/godot_window.sh IAF_DEFAULT_SETTINGS=1 -- --log-file <temp> \
#     --resolution 1920x1080 --path modern-iaf --write-movie <out.avi> --fixed-fps 30 \
#     -s ../modern-iaf/tests/_promo_movie.gd
extends "res://../tests/godot/base.gd"

const TimeOfDay := preload("res://shared/terrain/time_of_day.gd")
const DamageModel := preload("res://shared/mission/damage_model.gd")
const FPS := 30.0
## Each shot's length filmed (s): longer than the cut, so the cut can pick its part.
const LEN := {
	1: 6.0,
	2: 6.0,
	3: 6.0,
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
## The air shots' hour: the sun low in the east.
const AIR := 6.35
const DUSK := 16.9
## The last shot's start: over Beersheba, UTM m.
const SUNSET_AT := Vector3(668500, 3449000, 900)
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
## sim.bdb's Objects ids (data/db/units/*.json "number").
const SUFA := 1
const BARAK := 2
const ADIR := 3
## The gun's station in the stores (player_weapons.gd gun_trigger).
const GUN_STATION := 9

var tv: Node
## flight/fly.gd, loaded at the run (it needs the Settings autoload).
var _fly: GDScript
var _cam: Camera3D
## The shot's camera: a Callable giving [eye, look, fov] (world, deg) or a Transform3D and fov; empty: the game's.
var _cam_fn := Callable()
## Seconds into the shot being filmed.
var _shot_t := 0.0
var _black: ColorRect
var _title: Control
var _want: Array = []
var _stills := ""
var _tk: Node
var _rc := Vector3.ZERO
## The cockpit's HUD / helmet symbols hidden (shot 3: drawn flat on the screen, they float over the panel as the head
## pans).
var _no_hud := false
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
	AudioServer.set_bus_mute(AudioServer.get_bus_index("IafSpeech"), true)
	if _any([1, 2, 3, 4, 15]):
		await _adir_runway()
	if _any([5, 6, 7, 8, 9, 10, 11, 12, 13]):
		await _four_ship()
	if _any([16]):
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


## The title card: the game's name as the splash shows it, the English lockup over the Hebrew one at the same height
## (front_end.gd splash, Wizard.logo), in the picture's upper third, the jet below it; faded in by the shot.
func _make_title() -> Control:
	var Wizard: GDScript = load("res://setup/wizard.gd")
	var card := Control.new()
	card.set_anchors_preset(Control.PRESET_FULL_RECT)
	# A soft shade behind the lockups (the dawn sky is bright): black at 40 % at the top, gone by mid-picture.
	var shade := TextureRect.new()
	var g := GradientTexture2D.new()
	g.gradient = Gradient.new()
	g.gradient.set_color(0, Color(0, 0, 0, 0.4))
	g.gradient.set_color(1, Color(0, 0, 0, 0.0))
	g.fill_from = Vector2(0.5, 0.0)
	g.fill_to = Vector2(0.5, 0.5)
	shade.texture = g
	shade.stretch_mode = TextureRect.STRETCH_SCALE
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	card.add_child(shade)
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.alignment = BoxContainer.ALIGNMENT_BEGIN
	box.add_theme_constant_override("separation", 26)
	card.add_child(box)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 70)
	box.add_child(gap)
	for lang in ["en", "he"]:
		var name_of := str(settings().strings("res://setup/strings", lang).get("name", ""))
		var logo: TextureRect = Wizard.logo(lang, 160.0, name_of)
		logo.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		box.add_child(logo)
	card.modulate.a = 0.0
	card.visible = false
	return card


# --- The Adir at Nevatim -------------------------------------------------------------------------------------------


## Shots 1, 2, 3, 4 and 15: Scramble's runway start at Nevatim (the Adir lined up), at dawn.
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
	var rotate := func(i: int):
		if i == 0:
			_ev("ab")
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
		if i == 45:
			_ev("title")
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
	# 7 first, the flight just settled in its slots: the four-ship from its right rear quarter (the sun's side), the
	# camera pulling back low, the horizon in the picture.
	var wide := func() -> Array:
		var k: float = clampf(_shot_t / LEN[7], 0.0, 1.0)
		var mid := Vector3.ZERO
		for e in jets:
			mid += tv.runtime._world_of(e) / jets.size()
		var fr: Array = _flat(float(tv.flight.state().heading))
		var d := lerpf(55.0, 105.0, k * (2.0 - k))
		return [mid - fr[0] * d * 0.6 + fr[1] * d * 0.8 + Vector3(0, 0, d * 0.18), mid, 40.0]
	await _film(7, wide)
	if _any([13]):
		await _low_pass()
	# 5: the Sufa (Kidon 1-2, behind the lead's left wing) from the camera ship ahead and above it, long lens: its
	# conformal tanks and dorsal spine, the desert rushing under it, the camera ship drifting back.
	var sufa: Dictionary = jets[1] if jets.size() > 1 else lead
	await _film(5, _ship.bind(sufa, Vector3(45.0, -14.0, 22.0), Vector3(-3.0, 0.0, 0.0), 14.0))
	# 6: the Barak, the lead, from ahead-right and a little above on the sun's side, the flight behind it, the horizon
	# in the picture.
	await _film(6, _ship.bind(lead, Vector3(34.0, 52.0, 7.0), Vector3(-4.0, 0.0, -0.4), 13.0))
	print("four-ship slots: %s" % [[2, 3, 4].map(func(i): return snappedf(float(fa.state(i).slot_error), 0.1))])
	_hold_agl = -1.0
	await _let_go()
	if _any([8]):
		await _refuel()
	if _any([9, 10, 11, 12]):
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
	var at: Vector3 = tv.runtime._world_of(e)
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
		return after[0] >= 0 and i - after[0] > int(2.5 * FPS)
	# From beside the Barak's left wing, a little low: the boom coming down into the receptacle behind the canopy, the
	# Re'em's belly above, the ground far below.
	var beside := func() -> Array:
		var xf: Transform3D = tv.rig.global_transform
		var eye: Vector3 = xf * BOOM_EYE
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
	tv.views.set_head(Vector2.ZERO)
	var locked := [false]
	var lock := func(i: int):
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
	# The Python 5's shot at a second MiG 450 m ahead (the first is inside its minimum range), 20 km on.
	var fr: Array = _flat(float(tv.flight.state().heading))
	await _in_air(2500.0, 230.0, tv.player_world() + fr[0] * 20000.0, NORTH)
	_view(false)
	await fly(tv, 1.0)
	mig = _mig_ahead(450.0, -28.0)
	await _select_aa(func(): return w.stores.current_name() == "PYTH-5")
	check(w.stores.current_name() == "PYTH-5", "the Python 5 selected")
	await fly(tv, 0.5)
	w.radar.lock_key(String(mig.key))
	_tap(KEY_M, true)  # Shift + M: uncage
	await fly(tv, 0.3)
	# 10: the launch, the camera trailing the missile; 150 m short of the MiG the camera stops abeam of it on the sun's
	# side, 240 m off, and watches the hit from there.
	var before: int = w.missiles.size()
	_key(KEY_SPACE, true)
	var gone := await _until(func(): return w.missiles.size() > before, 2.0)
	_key(KEY_SPACE, false)
	check(gone, "the Python 5 away")
	if gone:
		var mis = w.missiles.back()
		var abeam := [Vector3.INF]
		var dead := [false]
		var trail := func() -> Array:
			var now: float = w.now
			var mp: Vector3 = mis.last_pos if mis.ended else mis.position(now)
			var tp: Vector3 = tv.runtime._world_of(mig)
			if not dead[0] and int(mig.state) >= 3:
				dead[0] = true
				_ev("kill")
			if abeam[0] != Vector3.INF:
				return [abeam[0], tp, 26.0]
			var mv: Vector3 = mis.velocity(now) if not mis.ended else Vector3(0, 1, 0)
			var d: Vector3 = mv.normalized() if mv.length() > 1.0 else Vector3(0, 1, 0)
			var side := Vector3(d.y, -d.x, 0).normalized()
			if mis.ended or (tp - mp).length() < 150.0:
				abeam[0] = tp + side * 240.0 - d * 40.0 + Vector3(0, 0, 30.0)
				_ev("abeam")
			return [mp - d * 14.0 + side * 3.0 + Vector3(0, 0, 2.5), mp + d * 120.0, 40.0]
		_view(false)
		_ev("launch")
		await _film(10, trail)
	print("the MiG: state %d" % int(mig.state))
	# 11: a hard break left with flares, from beside the right wingtip (the sun's side), the camera riding the jet.
	_view(false)
	var brk := func(i: int):
		tv.scripted_stick = Vector2(-0.9, 0.0) if i < 18 else Vector2(-0.1, 0.9)
		if i % 6 == 0 and i > 6:
			if i == 12:
				_ev("flares")
			w.dispense(w.Stores.FLARE)
		return false
	var tip := func() -> Array:  # behind the right wing, the horizon level
		var xf: Transform3D = tv.rig.global_transform
		var eye: Vector3 = xf.origin + xf.basis * Vector3(14.0, 3.0, 26.0)
		var b := Basis.looking_at(xf * Vector3(0.0, 0.0, -30.0) - eye, Vector3.UP)
		return [Transform3D(b, eye), 50.0]
	tv.throttle = 1.0
	tv._throttle_event()
	await _film(11, tip, brk)
	await _let_go()
	# 12: the gun selected, a second MiG in the gun sight 260 m ahead, a burst.
	await _in_air(2500.0, 230.0, Vector3.INF, NORTH)
	await _select_aa(func(): return w.stores.cur == GUN_STATION)
	check(w.stores.cur == GUN_STATION, "the gun selected (%s)" % w.stores.current_name())
	await fly(tv, 1.0)
	mig = _mig_ahead(260.0, 5.0)
	_view(true)
	tv.views.set_head(Vector2.ZERO)
	var killed := [false]
	var burst := func(i: int):
		if i == 15:
			_ev("gun")
			w.gun_trigger()
		if not killed[0] and float(mig.damage) >= DamageModel.SMOKE_AT:  # the rounds' hits set it burning
			killed[0] = true
			_ev("kill")
		if i == 60:
			w.gun_stop()
		return false
	await _film(12, Callable(), burst)
	w.gun_stop()
	_view(false)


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


## Shot 13: the four-ship low over the desert coming at the camera, on the ground 70 m beside its track on the sun's
## side, panning as the flight passes, the lens just wide enough for the flight and the horizon (long while it is far).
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
	var cam: Vector3 = me + fr[0] * (v * 4.5) + fr[1] * 70.0
	cam.z = _ground(cam) + 1.8
	var jets := _jets()
	var best := [INF, false]
	var look := func() -> Array:
		var mid := Vector3.ZERO
		for e in jets:
			mid += tv.runtime._world_of(e) / jets.size()
		var dist: float = (mid - cam).length()
		if dist < best[0]:
			best[0] = dist
		elif not best[1]:
			best[1] = true  # the closest point passed
			_ev("pass")
		# The flight above the picture's middle and the horizon as far below it: the lens just wide enough for both.
		var flat := Vector2(mid.x - cam.x, mid.y - cam.y).length()
		var e := atan2(mid.z - cam.z, flat)
		var fov := clampf(rad_to_deg(e + 2.0 * atan(24.0 / dist)) + 3.0, 8.0, 60.0)
		var aim := Vector3(mid.x, mid.y, cam.z + flat * tan(e * 0.5))
		return [cam, aim, fov]
	await _film(13, look)


# --- The Adir at sunset --------------------------------------------------------------------------------------------


## Shot 16: the Adir over Beersheba at sunset heading west into the sun, the camera ahead of it on the sun's side
## and a little above (the jet lit, the desert behind it: the volumetric clouds' temporal blend leaves trails behind a
## jet crossing them), swinging slowly round its nose.
func _sunset() -> void:
	var s := settings()
	var fc := {"flight": 1, "area": "Hatzerim", "home": "Nevatim", "seed": 7, "start": "air"}
	var id := sim_mission("nevatim_free")
	_fly.prepare_free(id, fc)
	s.free_combat = fc
	s.particle_effects = false  # no wingtip streamers (vapour_fx.gd) trailing in the orbit
	await _start(id)
	_hour(DUSK)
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
	var orbit := func() -> Array:
		var j: Vector3 = tv.player_world()
		var fr: Array = _flat(float(tv.flight.state().heading))
		var a: float = 0.55 + _shot_t * 0.06
		return [j + fr[0] * 26.0 * cos(a) - fr[1] * 26.0 * sin(a) + Vector3(0, 0, 7.0), j + Vector3(0, 0, -1.0), 40.0]
	var go := func(i: int):
		if i == 0:
			_ev("button")
		return false
	await _film(16, orbit, go)
