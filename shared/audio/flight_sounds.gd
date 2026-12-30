# In-flight sounds of the player's own aircraft (docs/sound.md): a port of the original sound
# manager's rules for the player (engine object sound FUN_004c3c10 / FUN_004c3e00, player
# controller FUN_00448b20 / FUN_0044a240, engine object FUN_0045aa80, flight-model touchdown
# FUN_005bb9f0, unit destroy FUN_004a86b0, eject FUN_004a8100). Which sound plays, its file, loop,
# volume, 3-D distances and logical channel come from the original table SoundProp.trx
# (shared/audio/sound_table.gd); the rules below only pick the sound code.
# Generic for every aircraft: the engine set is the same for all types (the engine rule applies to
# every object of class 0x1e); the only per-type data is whether the jet has the Betty voice
# warnings (BETTY_TYPES).
# Better than 1998 (allowed): Godot's resampler for the pitch changes and positional panning of the
# 3-D sounds; the distance rule itself is DirectSound's (min / max distance of the table).
#
# Host: terrain_view (flight, rig, terrain, gear_down, flaps, flaps_state, brakes, in_cockpit); the
# node polls it every frame. Tests call update() directly.
extends Node3D

const SoundBuses := preload("res://shared/audio/sound_buses.gd")
const SoundTable := preload("res://shared/audio/sound_table.gd")
const Gauges := preload("res://shared/cockpit/gauges.gd")

## Aircraft types whose player controller carries the Betty voice warnings: ctl+0x964, set per type
## code in FUN_00447e70 (switch @447e95, byte table 0x448094): F-16 100, F-15 110, Lavi 140,
## MiG-29 180, F-4 200 = 1; F-4 120, Kfir 130, MiG-21 150, MiG-23 160, MiG-25 170, Mirage 190,
## 210 / 220 / 225 = 0. Ours: an aircraft definition's voice.betty (has_betty).
const BETTY_TYPES := [100, 110, 140, 180, 200]
## With the Real HUD (Extras > HUD; docs/real-betty.md, docs/deviations.md) the dive and height calls follow the real
## jet: "f16" its VMS (GAAF "Pull up" and CARA ALOW "Altitude", iaf_avionics::gaaf), "gaaf" the pull-up call only
## (the F-35I, Auto-GCAS lineage [R]), "original" the game's Betty (Kurnass 2000, Lavi: no source either way); any
## other type has none (F-15C: no pull-up call in the sources; F-4E, Kfir, Mirage: no voice). Ours: an aircraft
## definition's voice.real (real_voice).
const REAL_VOICE := {100: "f16", 140: "original", 200: "original"}
## Extras "Real Betty" (docs/real-betty.md §1, §5; deviations.md): the real jet's voice set by bdb type, spoken with
## Modern IAF's clips (iaf_avionics::betty::real_call): "vms" the F-16 (Barak, Sufa), "f15" the F-15 (Baz, Ra'am),
## "tones" the F-4E, Kfir and Mirage (no voice); any other type its aircraft definition's voice.real_betty, else
## "original" (the game's Betty: the Kurnass 2000 and the Lavi, no source either way).
const REAL_BETTY := {100: "vms", 110: "f15", 120: "tones", 130: "tones", 190: "tones"}
## The per-frame rules (the engine loop's code, pitch and gain with the [Sound] registry defaults of
## FUN_004c3ac0, Extras' afterburner rise and cut, Modern IAF's dry loop, JFS spool and wind level, the levers, the AoA
## tone, the Betty timers, the fuel calls, the touchdown) are IafFlightSounds (crates/iaf-flight/src/sound_rules.rs);
## this node keeps the players and applies what it returns.
## Modern IAF: the light-off plays SFX_AB_LIGHT LIGHT_OFF_DB under its level.
const LIGHT_OFF_DB := -6.0
const FT_PER_M := 3.281  # 0x600b34
## "Altitude" below 100 ft above the terrain with the gear handle up (FUN_0044fe30, 0x600aa8).
const ALT_WARN_FT := 100.0

var host: Node
## Engine only (an AI jet, docs/sound.md §3): its IafFlight and entity; `host` then only gives the view
## (`in_cockpit`). Set by create_engine().
var engine_flight = null
var engine_ent: Dictionary = {}
var type_code := 100
var betty := true
## Runway under the wheels (terrain flag f & 0x30, set by the host from terrain.gd surface_at).
var on_runway := false
var table: RefCounted

## Engine object sound (slot 0): the current code and pitch (FUN_004c3e00).
var engine_code := ""
## Modern IAF: the jet's own engine loops, the engine rows' sub (airframe.json `engine_sound`), "None" the F-16's.
var _engine_sub := "None"
var engine_pitch := 1.0
var _engine: AudioStreamPlayer3D
## A twin's left engine (Modern IAF, the F-15I: st.twin_rpm): its own loop by its own RPM, the engine rules' second
## instance (_update_engine2); each loop 3 dB down, the pair as loud as the one loop (sound.md §1.4).
var _engine2: AudioStreamPlayer3D
var _engine2_row := {}
var _rules2 = null
const TWIN_GAIN := 0.7071
var _engine_row := {}
var _tail: AudioStreamPlayer3D  # the loop swapped out, fading (ab_sound_real)
var _tail_row := {}
var _jfs: Node = null  # the JFS whine's player (core_sound_real)
var _wind: Node = null  # the wind loop's player (core_sound_real)
## Handles of the controller's loops / timers.
var _speed_brake_loop: Node = null  # ctl+0x8cc
var _aoa_loop: Node = null  # ctl+0x8c4
## The per-frame rules (IafFlightSounds) and, with IAF_AI_CHECK=1, the old GDScript ones beside them
## (tests/godot/oracle_sound.gd).
var rules = ClassDB.instantiate("IafFlightSounds")
var _old = load("res://../tests/godot/oracle_sound.gd").new() if OS.get_environment("IAF_AI_CHECK") == "1" else null
## The F-35I's AUTO RECOVERY switch off (cockpit3d_controls.gd "auto_recovery"): no "Pull up" (inferred: the call is
## the automatic recovery's, the Auto-GCAS lineage of REAL_VOICE's "gaaf").
var gcas_off := false
var _real_voice := ""  # real_voice(type_code)
var _betty_set := "original"  # Real Betty: betty_set(type_code) with Modern IAF's voices loaded
var _crashed := false
## Logical channels (soundprop column "channel"): the sound playing and those waiting.
var _channels := {}
## 3-D players and their rows (distance rule each frame).
var _players3d: Array = []
## For tests: every sound started, as "CODE/SUB1" (or the file for plain wavs).
var played: Array[String] = []


## A new FlightSounds node (the script loads itself lazily: a preload of its own path is a cycle).
static func _new() -> Node:
	return load("res://shared/audio/flight_sounds.gd").new()


## True when a jet of bdb type `type` carries the Betty voice warnings (BETTY_TYPES, else its aircraft definition).
static func has_betty(type: int) -> bool:
	return type in BETTY_TYPES or bool(Settings.airframe(type).get("voice", {}).get("betty", false))


## The Real HUD's voice of a jet of bdb type `type` (REAL_VOICE, else its aircraft definition's voice.real), "" none.
static func real_voice(type: int) -> String:
	return REAL_VOICE.get(type, Settings.airframe(type).get("voice", {}).get("real", ""))


## The Real Betty voice set of a jet of bdb type `type` (REAL_BETTY, else its aircraft definition's voice.real_betty).
static func betty_set(type: int) -> String:
	return REAL_BETTY.get(type, Settings.airframe(type).get("voice", {}).get("real_betty", "original"))


## The Betty call the jet speaks for the game's call `sub` (BTY_ALT…): `sub` itself with the game's Betty; with Real
## Betty the sim's sub code its real jet says (IafRealHud.real_betty), "" when it says nothing.
func betty_call(sub: String) -> String:
	if _betty_set == "original":
		return sub
	return ClassDB.class_call_static("IafRealHud", "real_betty", _betty_set, sub)


static func create(host_node: Node, type: int) -> Node:
	var n = _new()
	n.name = "FlightSounds"
	n.host = host_node
	n.type_code = type
	return n


## An AI jet's engine (slot 0 of its object sound, the same rows as the player's, FUN_004c3e00): a child of
## its model, so it goes with it.
static func create_engine(view_host: Node, flight, ent: Dictionary) -> Node:
	var n = _new()
	n.name = "EngineSound"
	n.host = view_host
	n.engine_flight = flight
	n.engine_ent = ent
	return n


## Every sound stopped for good (`silence`, Settings.eject_ends_sortie): nothing plays any more.
var silenced := false
## Modern IAF (radio_stop): the flight's net no longer heard (the player's jet destroyed; docs/radio.md §5).
var radio_off := false
## The open line's group (phrase_group), the last group number given, and the group of the line being said.
var _group := 0
var _group_seq := 0
var _group_live := -1
## Where the open urgent line's next part goes in the queue (-1: not urgent).
var _urgent_at := -1
## Ours, the F-16's VOICE MESSAGE switch at INHIBIT (cockpit3d.gd _systems): no Betty call (T.O. GR1F-16CJ-1 p. 1-146:
## "Placing the switch to INHIBIT disables all voice messages").
var vms_inhibit := false
## Ours, the F-16's COMM 1 (UHF) knob (cockpit3d.gd audio_gain): the radio's level, nothing at OFF.
var radio_gain := 1.0
## Ours, the F-16's LG warning horn (gear_horn): "an intermittent fixed volume signal which sounds in the headset" (T.O.
## GR1F-16CJ-1 p. 1-106); its pitch and rhythm inferred: HORN_HZ, half of each HORN_S on.
const HORN_HZ := 800.0
const HORN_S := 0.5
var _horn: AudioStreamPlayer


func silence() -> void:
	silenced = true
	for c in get_children():
		if c is AudioStreamPlayer or c is AudioStreamPlayer3D:
			c.stop()
	# The speech channel's players go (a radio line's subtitle lasts while its player lives: flight_ui.gd).
	var ch: Dictionary = _channels.get(101, {"cur": null, "queue": []})
	for p in ch.queue + [ch.cur]:
		if p is Node and is_instance_valid(p):
			p.queue_free()
	_channels.erase(101)


func _ready() -> void:
	SoundBuses.apply()
	betty = has_betty(type_code)
	rules.set_betty(betty)
	if _old != null:
		_old.betty = betty
	_real_voice = real_voice(type_code)
	_f15c = String(Settings.airframe(type_code).get("warnings", "")) == "f15c"
	_ows = _f15c or bool(Settings.airframe(type_code).get("ows", false))
	table = SoundTable.load_table()
	if Settings.core_sound_real():
		_engine_sub = String(Settings.airframe(type_code).get("engine_sound", "None"))
	if _ows and (Settings.core_sound_real() or not table.betty_rows.is_empty()):
		# The F-15I speaks only its own voice warnings (_f15_warnings, TO 1F-15E-1 p. 1-39): none of the game's calls
		# (Modern IAF, or Extras Real Betty).
		_betty_set = "f15e"
	elif not table.betty_rows.is_empty():
		_betty_set = betty_set(type_code)
	# The engine rows are all of one class: the engine's player takes the first's bus (sound_buses.gd bus_for).
	var engine_bus := SoundBuses.bus_for(table.row("SFX_START_ENGINE"))
	_engine = AudioStreamPlayer3D.new()
	_engine.bus = engine_bus
	_setup_3d(_engine)
	add_child(_engine)
	_engine2 = AudioStreamPlayer3D.new()
	_engine2.bus = engine_bus
	_setup_3d(_engine2)
	add_child(_engine2)
	_tail = AudioStreamPlayer3D.new()
	_tail.bus = engine_bus
	_setup_3d(_tail)
	add_child(_tail)


func _process(_delta: float) -> void:
	if silenced:
		return
	_radio_rate(_channels.get(101, {}).get("cur"))
	if engine_flight != null:
		_engine_only()
		return
	if host != null:
		var f = host.get("flight")
		if f != null:
			var st: Dictionary = host.flight_state()
			if not st.is_empty():
				global_position = host.rig.global_position
				# The ground with the scenery's roofs and tree tops (docs/scenery.md §4): the warnings call the building.
				var ground = host.scene_ground(host.rig.position)
				var wp = host.get("weapons")
				var ck = host.get("cockpit")
				update(
					st,
					{
						"gear_down": host.gear_down,
						"flaps": host.flaps,
						"flaps_state": host.flaps_state,
						"brakes": host.speed_brake_out(),
						"in_cockpit": host.in_cockpit,
						"agl_m": st.position.y - ground if ground != null else 1.0e6,
						"pitch": float(st.get("pitch", 0.0)),
						"hud_mode": int(wp.hud_mode) if wp != null else 0,
						"kcas": float(ck.state.get("ias_kt", st.speed_kt)) if ck != null else float(st.speed_kt),
						"radalt_danger": Gauges.radalt_danger(ck) if ck != null else null,
					}
				)
	_update_3d()


## One frame: `st` = IafFlight.state(), `inp` = the host's levers and view (gear_down, flaps,
## flaps_state, brakes, in_cockpit, agl_m, pitch (degrees), hud_mode, kcas).
func update(st: Dictionary, inp: Dictionary) -> void:
	var now: float = st.get("time", 0.0)
	var airborne: bool = not st.on_ground
	var inside: bool = inp.get("in_cockpit", true)
	if _crashed:
		return
	if st.get("crashed", false):
		_crash()
		return
	var twin: PackedStringArray = st.get("twin_phase", PackedStringArray())
	var twin_rpm: PackedFloat32Array = st.get("twin_rpm", PackedFloat32Array())
	if twin.size() == 2:
		var ab: PackedInt32Array = st.twin_ab
		_update_engine(ab[1], twin_rpm[1], inside, true)
		_update_engine2(ab[0], twin_rpm[0], inside)
	else:
		_update_engine(int(st.afterburner), float(st.rpm), inside)
	if Settings.core_sound_real():
		if twin.size() == 2:
			_jfs_twin(twin)
		else:
			_jfs_update(String(st.get("start_phase", "")), float(st.rpm))
		_wind_update(float(inp.get("kcas", 0.0)), inside)
	if Settings.modern_mfds():
		_nav_tones(now)
	SoundBuses.set_view(inside)
	# Levers: the host changes them only when the original accepts the command.
	var lv: int = _call(
		"levers", [inp.gear_down, float(inp.flaps), int(inp.get("flaps_state", 0)), inp.brakes, airborne]
	)
	if lv & 1:
		play("SFX_LANDING_GEAR")  # GEV 0xe (@44d26e): gear lever, both ways
	if lv & 2:
		play("SFX_FLAPS")  # GEV 0xc (@44cc36): flaps lever while not moving
	if lv & 4:
		_speed_brake_toggle(inp.brakes, airborne)
	if lv & 8:
		_touchdown(float(st.gear))
	# Per frame (FUN_00448b20); the F-15I's own tones in its place (_f15_warnings).
	if _ows:
		_f15_warnings(st, inp, airborne)
	else:
		_aoa_warning(_call("aoa", [float(st.get("drag_x", 0.0)), airborne], true))
	if inp.brakes:
		if airborne:
			if _speed_brake_loop == null:
				_speed_brake_loop = play("SFX_SPEED_BREAKES_LOOP")
		elif _speed_brake_loop != null:
			_stop(_speed_brake_loop)
			_speed_brake_loop = null
	var h_ft := float(inp.get("agl_m", 1.0e6)) * FT_PER_M
	# The real jet's dive and height calls with the Real HUD, and with Real Betty's voices.
	var real: bool = Settings.hud_style == "real" or _betty_set != "original"
	var voice: String = _real_voice if real else "original"
	# Better radar_alt (the MiG-29): its danger-height warning replaces the 100 ft rule, with either HUD.
	var radalt = inp.get("radalt_danger")
	if voice == "original" or radalt != null:
		var hud_mode := int(inp.get("hud_mode", 0)) if voice == "original" else -1
		var low: bool = radalt if radalt != null else h_ft < ALT_WARN_FT
		_altitude_warning(low, h_ft, inp.gear_down, now, float(inp.get("pitch", 0.0)), hud_mode)
	else:
		_real_warning(voice, h_ft, st, inp, now)
	if _call("fuel", [float(st.get("fuel_lbs", 1.0e6))]):
		play("VOC_BBETTY", "BTY_FUEL")  # FUN_0045aa80
	_inside = inside


var _inside := true

# --- engine (FUN_004c3e00 via FUN_004c3c10, every frame and on throttle events) -----------------


## An AI jet: the engine rule from its flight model; the unit destroyed (state 5, FUN_004a86b0 → FUN_004c4310)
## or crashed stops it.
func _engine_only() -> void:
	var p = engine_ent.get("pilot")  # its AI pilot's state, read at its step (ai_flights.gd)
	var st: Dictionary = p.state() if p != null else engine_flight.state()
	if st.is_empty() or st.get("crashed", false) or int(engine_ent.get("state", 0)) >= 5:
		if engine_code != "":
			_engine.stop()
			_tail.stop()
			engine_code = ""
			_engine_row = {}
			rules.engine_stop()
			if _old != null:
				_old.engine_code = ""
		return
	var inside: bool = host != null and bool(host.get("in_cockpit"))
	_update_engine(int(st.afterburner), float(st.rpm), inside)
	_update_3d()


## The engine row of `code`: the jet's own, else the one every jet has.
func _engine_table(code: String) -> Dictionary:
	var own: Dictionary = table.row(code, _engine_sub)
	return own if not own.is_empty() else table.row(code)


func _update_engine(stage: int, rpm: float, inside: bool, twin := false) -> void:
	var dt := get_process_delta_time()
	var playing := (1 if _engine.playing else 0) | (2 if _tail.playing else 0)
	var core := Settings.core_sound_real()
	var real := Settings.ab_sound_real()
	var at := _tail.get_playback_position() if _tail.playing else 0.0
	var out: int = _call("engine", [stage, rpm, core, real, playing, dt])
	var code: String = rules.code()
	engine_pitch = rules.pitch()
	if _old != null:
		_old.same("engine code", code, _old.engine_code)
		_old.same("engine pitch", engine_pitch, _old.engine_pitch)
		_old.same("engine gain", rules.gain(), _old._gain)
	if out & 1:
		# Stage 1 <-> 2: the same burner, no restart.
		engine_code = code
		_engine_row = _engine_table(code)
	elif out & 2:
		if out & 8:
			_start_tail()
		if out & 16:
			play("SFX_AB_LIGHT")
		# A new code stops the slot's sound and starts the new one (FUN_004c42a0 + FUN_004c4ea0); re-lit while the
		# cut's tail fades, the burner goes on from where the tail is.
		engine_code = code
		_engine.stop()
		_engine_row = _engine_table(code)
		var s: AudioStream = table.stream(_engine_row)
		_engine.stream = _looped(s) if s != null and _engine_row.cyclic else s
		if s != null:
			# SFX_LANDING (engine off) is landing.wav, 86 samples of near-silence; looped that short it
			# becomes an audible tone here, so it is not played (silence, as intended; docs/deviations.md).
			if code != "SFX_LANDING":
				_engine.play(at if out & 4 else 0.0)
			played.append(code + "/None")
	_engine.pitch_scale = engine_pitch
	_engine.set_meta("base_volume", _row_volume(_engine_row, inside) * rules.gain() * (TWIN_GAIN if twin else 1.0))
	if _tail.playing:
		var l: float = _call("tail", [dt])
		if l < 0.0:
			_tail.stop()
		else:
			_tail.set_meta("base_volume", _row_volume(_tail_row, inside) * l)


## A rule of IafFlightSounds (`rules`) called with `args`; with IAF_AI_CHECK=1 the old GDScript one beside it on the
## same inputs (`stateless`: a static one), counted as rule "sound".
func _call(rule: String, args: Array, stateless := false) -> Variant:
	var got = (
		rules.callv(rule, args) if not stateless else ClassDB.class_call_static.callv(["IafFlightSounds", rule] + args)
	)
	if _old != null:
		_old.same(rule, got, _old.callv(rule, args))
	return got


## A twin's left engine: the engine rules' code, pitch and gain by its own RPM and burner stage; the burner's light-off
## thump and the burner cut's tail stay the right engine's loop's; at its fuel cut the loop follows its RPM's run-down.
func _update_engine2(stage: int, rpm: float, inside: bool) -> void:
	if _rules2 == null:
		_rules2 = ClassDB.instantiate("IafFlightSounds")
	var playing := 1 if _engine2.playing else 0
	var out: int = _rules2.engine(
		stage, rpm, Settings.core_sound_real(), Settings.ab_sound_real(), playing, get_process_delta_time()
	)
	if out & 2:
		var code: String = _rules2.code()
		_engine2.stop()
		_engine2_row = _engine_table(code)
		var s: AudioStream = table.stream(_engine2_row)
		_engine2.stream = _looped(s) if s != null and _engine2_row.cyclic else s
		if s != null and code != "SFX_LANDING":
			_engine2.play()
	elif out & 1:
		_engine2_row = _engine_table(_rules2.code())
	_engine2.pitch_scale = _rules2.pitch()
	_engine2.set_meta("base_volume", _row_volume(_engine2_row, inside) * _rules2.gain() * TWIN_GAIN)


## The F-15's one JFS for both engines (TO 1F-15E-1 p. 1-9, 2-7; IafFlightSounds.jfs_twin): it runs from the first
## start until both engines run or its switch goes OFF (IafFlight.twin_power `jfs_gen`), its whine dipping at each
## clutch engagement and 8 % higher while coupled; a light-off thump for each engine. SFX_JFS_F15 is the free-running
## JFS (freesound 221664, sound.md §1.4).
func _jfs_twin(phases: PackedStringArray) -> void:
	for i in 2:
		if rules.twin_light(i, phases[i]):
			var p := play("SFX_AB_LIGHT")
			if p != null:
				p.set_meta("base_volume", float(p.get_meta("base_volume")) * db_to_linear(LIGHT_OFF_DB))
	var runs: bool = host.flight != null and host.flight.twin_power().get("jfs_gen", false)
	var j: Vector2 = rules.jfs_twin(phases[0], phases[1], runs, get_process_delta_time())
	if j.x <= 0.0:
		if _jfs != null:
			_stop(_jfs)
			_jfs = null
		return
	if _jfs == null:
		_jfs = play("SFX_JFS_F15")
		if _jfs == null:
			return
	_jfs.pitch_scale = (0.5 + 0.5 * j.x) * j.y
	_jfs.set_meta("base_volume", _row_volume(table.row("SFX_JFS_F15"), _inside) * smoothstep(0.0, 1.0, j.x))


## The JFS whine (Modern IAF): spools up while the start runs below JFS_OFF_RPM, winds down after; pitch 0.5 → 1.
## The light-off (the start's "accel" phase begins): the low thump.
func _jfs_update(phase: String, rpm: float) -> void:
	if _call("jfs_light", [phase]):
		var p := play("SFX_AB_LIGHT")
		if p != null:
			p.set_meta("base_volume", float(p.get_meta("base_volume")) * db_to_linear(LIGHT_OFF_DB))
	var spin: float = _call("jfs", [phase, rpm, get_process_delta_time()])
	if spin <= 0.0:
		if _jfs != null:
			_stop(_jfs)
			_jfs = null
		return
	if _jfs == null:
		_jfs = play("SFX_JFS")
		if _jfs == null:
			return
	_jfs.pitch_scale = 0.5 + 0.5 * spin
	_jfs.set_meta("base_volume", _row_volume(table.row("SFX_JFS"), _inside) * smoothstep(0.0, 1.0, spin))


## The wind over the canopy (Modern IAF): the SFX_WIND loop, its amplitude as the dynamic pressure, at most the row's.
func _wind_update(kcas: float, inside: bool) -> void:
	var share: float = _call("wind", [kcas], true)
	if share < 0.0:
		if _wind != null:
			_stop(_wind)
			_wind = null
		return
	if _wind == null:
		_wind = play("SFX_WIND")
		if _wind == null:
			return
	var vol := _row_volume(table.row("SFX_WIND"), inside) * share
	_wind.set_meta("base_volume", vol)
	_wind.volume_db = linear_to_db(maxf(vol, 0.0001))


## The loop playing goes on on the tail player from where it is and at its level, fading out (IafFlightSounds holds
## the fade).
func _start_tail() -> void:
	_tail.stream = _engine.stream
	_tail.pitch_scale = _engine.pitch_scale
	_tail_row = _engine_row
	_tail.set_meta("base_volume", _row_volume(_tail_row, _inside) * rules.tail_level())
	_tail.play(_engine.get_playback_position())


# --- controller rules ---------------------------------------------------------------------------


## GEV 0x11 (@44c97b): the air brake sound on every toggle; the loop starts when the brake comes out
## in the air, otherwise a running loop stops.
func _speed_brake_toggle(on: bool, airborne: bool) -> void:
	play("SFX_SPEED_BREAKES")
	if on and _speed_brake_loop == null:
		if airborne:
			_speed_brake_loop = play("SFX_SPEED_BREAKES_LOOP")
			return
	if _speed_brake_loop != null:
		_stop(_speed_brake_loop)
		_speed_brake_loop = null


## AoA warning tone (SFX_WARNING / WRN_AOA, cyclic): on while the condition holds (@449247).
func _aoa_warning(on: bool) -> void:
	if on:
		if _aoa_loop == null:
			_aoa_loop = play("SFX_WARNING", "WRN_AOA")
	elif _aoa_loop != null:
		_stop(_aoa_loop)
		_aoa_loop = null


## FUN_0044fe30 (IafFlightSounds.altitude): `low` (below 100 ft above the terrain; ours: the MiG-29's radar altimeter
## danger height with Better radar_alt) with the gear handle up, Betty "altitude" at once and every 4 s (only on jets
## with Betty). Otherwise, diving in an air-to-ground HUD mode (pull_up), Betty "pull up" at once and every 4 s.
func _altitude_warning(low: bool, h_ft: float, gear_down: bool, now: float, pitch: float, mode: int) -> void:
	_betty(_call("altitude", [low, h_ft, gear_down, now, pitch, mode]))


## The Real HUD's dive and height calls (REAL_VOICE): "Altitude" (F-16) every 4 s while CARA ALOW holds, "Pull up"
## once when the GAAF advisory starts (the aural message plays to its end and comes again on the next advisory).
func _real_warning(voice: String, h_ft: float, st: Dictionary, inp: Dictionary, now: float) -> void:
	var vs := float(st.get("vs_fpm", 0.0))
	# The ALOW height: the DED's ALOW page in Modern IAF (cockpit.gd ufc), gaaf.rs's 300 ft otherwise.
	var ck = host.get("cockpit") if host != null else null
	var alow := float(ck.state.get("alow_ft", 300.0)) if ck != null else 300.0
	# The CARA's height only with its RDR ALT switch on (cockpit.up; always on in the original game): off, neither
	# voice speaks, as the HUD's R row and break X go (hud.gd).
	var cara = h_ft if ck == null or ck.up("rdr_alt") else null
	var low: bool = voice == "f16" and ClassDB.class_call_static("IafRealHud", "alow", cara, vs, inp.gear_down, alow)
	var g: bool = (
		voice != ""
		and not gcas_off
		and ClassDB.class_call_static(
			"IafRealHud",
			"gaaf",
			cara,
			float(inp.get("kcas", st.get("speed_kt", 0.0))),
			float(st.get("speed", 0.0)),
			vs,
			float(st.get("roll", 0.0)),
			inp.gear_down,
			int(inp.get("hud_mode", 0)) in [4, 5, 6, 7]
		)
	)
	var out: int = _call("real_warning", [low, g, now])
	if out & 1:
		play("VOC_BBETTY", "BTY_ALT")
	if out & 2:
		play("VOC_BBETTY", "BTY_PULL_UP")


## The Betty calls due (IafFlightSounds bits: 1 "altitude", 2 "pull up"; MCockpitSoundEvent, vtbl 0x600ce8).
func _betty(out: int) -> void:
	if out & 1:
		play("VOC_BBETTY", "BTY_ALT")
	if out & 2:
		play("VOC_BBETTY", "BTY_PULL_UP")


## The F-16 ICP's WARN RESET (terrain_view.gd command 252): the repeating "Altitude" stops until its condition comes
## again (T.O. GR1F-16CJ-1 page 1-145: WARN RESET resets the voice warnings for subsequent activation).
func warn_reset() -> void:
	rules.warn_reset()
	if _old != null:
		_old.warn_reset()


## The Real "Altitude" call's timer (< 0 off) and its WARN RESET, set (tests).
func set_alt(timer: float, reset: bool) -> void:
	rules.set_alt(timer, reset)
	if _old != null:
		_old._alt_timer = timer
		_old._alt_reset = reset


## FUN_0044fe30's pull-up rule (also the HUD break X, S+0x1024; IafFlightSounds.pull_up): outside the "altitude" case
## (below 100 ft with the gear handle up), the nose below the horizon by more than h_ft·0.01 degrees in HUD mode 4
## (A-G gun), 5 or 6 (bombs). The gear handle does not matter here.
static func pull_up(h_ft: float, gear_down: bool, pitch_deg: float, hud_mode: int) -> bool:
	return IafFlightSounds.pull_up(h_ft, gear_down, pitch_deg, hud_mode)


## FUN_005bb9f0 @5bbd1e: touchdown with the landing check passed (a failed one is a crash). Gear
## fully down: SFX_TOUCHDOWN; belly: SFX_SCREECH only on a runway.
func _touchdown(gear: float) -> void:
	var t: int = _call("touchdown", [gear, on_runway], true)
	if t == 1:
		play("SFX_TOUCHDOWN")
	elif t == 2:
		play("SFX_SCREECH")


## Destroyed (unit state 5 -> FUN_004a86b0): the explosion effect of an aircraft (FUN_0059df20,
## classes 1/2/3/0x1c -> SFX_AIRCRAFT_EXPLODED, 3-D at the jet) and the object's sounds stop
## (FUN_004c4310). The controller's loops end with the player.
func _crash() -> void:
	_crashed = true
	_warning_tone(Vector2.ZERO)
	for id in _nav_players:
		_nav_tone(id, "", 0.0, Callable())
	_engine.stop()
	_engine2.stop()
	_tail.stop()
	engine_code = ""
	for h in [_speed_brake_loop, _aoa_loop, _jfs, _wind]:
		if h != null:
			_stop(h)
	_speed_brake_loop = null
	_aoa_loop = null
	_jfs = null
	_wind = null
	rules.crash()
	if _old != null:
		_old.crash()
	play("SFX_AIRCRAFT_EXPLODED")


## The ejection (unit state 3 -> FUN_004a8100): "Eject! Eject!" (VOC_WINGMAN / WINGMAN_EJECT_EJECT,
## eject.wav) for the player. Called by the ejection code.
func play_eject() -> Node:
	return play("VOC_WINGMAN", "WINGMAN_EJECT_EJECT")


# --- playing a table sound (FUN_004c4ea0) --------------------------------------------------------


## Plays the row of `code` / `sub1`; returns its player (null when the row or its file is missing).
## Resident rows: volume = table volume (inside / outside the cockpit) × the category bus; 3-D rows
## sit at the jet. Non-resident rows go through FUN_004c5450 -> FUN_004c5470: plain wav, speech
## volume, no table volume (quirk kept: e.g. the touchdown and screech follow the speech slider);
## channel 101 is the phrase channel of the mission voices.
func play(code: String, sub1 := "None") -> Node:
	if silenced:
		return null
	var r: Dictionary = table.row(code, sub1) if table != null else {}
	if code == "VOC_BBETTY" and vms_inhibit:
		return null
	if code == "VOC_BBETTY" and _betty_set != "original":
		r = table.betty_rows.get(betty_call(sub1), {})  # Real Betty: the sim's clip, or silent
	if r.is_empty():
		return null
	var s: AudioStream = table.stream(r)
	if s == null:
		return null
	played.append("%s/%s" % [code, sub1])
	var p: Node
	var resident: bool = r.resident
	if resident and r.is3d:
		var p3 := AudioStreamPlayer3D.new()
		_setup_3d(p3)
		p = p3
	else:
		p = AudioStreamPlayer.new()
	p.bus = SoundBuses.bus_for(r) if resident else SoundBuses.SPEECH
	p.stream = _looped(s) if resident and r.cyclic else s
	var vol := _row_volume(r, _inside) if resident else 1.0
	p.set_meta("base_volume", vol)
	p.volume_db = linear_to_db(maxf(vol, 0.0001))
	add_child(p)
	if resident and r.is3d:
		_players3d.append([p, r])
	if not (resident and r.cyclic):
		p.finished.connect(_on_finished.bind(p))
	var ch: int = r.channel if resident else (101 if r.channel == 101 else 0)
	if ch != 0:
		_channel_play(ch, p)
	else:
		p.play()
	return p


## Modern IAF: a far explosion's boom (an intercept, terrain_view.gd `_intercepted`): the clip of `code` played at
## `at` (global) `delay` s later (the sound's way at 343 m/s), `db` fainter and, as the air takes the highs
## (IafFx.boom's cut-off `cut` Hz), pitched down to 0.6; out of the distance rule (that floors at its 3 km). Nothing
## when silenced. `sub`: the row's sub code.
func far_boom(code: String, at: Vector3, delay: float, db: float, cut: float, sub := "None") -> void:
	if silenced or table == null:
		return
	var r: Dictionary = table.row(code, sub)
	var s: AudioStream = table.stream(r) if not r.is_empty() else null
	if s == null:
		return
	if delay > 0.0:
		await get_tree().create_timer(delay, false).timeout
	if silenced or not is_inside_tree():
		return
	var p := AudioStreamPlayer3D.new()
	_setup_3d(p)
	p.bus = SoundBuses.bus_for(r)
	p.stream = s
	p.volume_db = linear_to_db(maxf(_row_volume(r, _inside), 0.0001)) + db
	# The player's filter acts only with a distance attenuation (off here): the duller far boom is played lower.
	p.pitch_scale = clampf(0.6 + 0.4 * cut / 8000.0, 0.6, 1.0)
	p.top_level = true
	add_child(p)
	p.global_position = at
	played.append("%s/far" % (code if sub == "None" else sub))
	p.finished.connect(p.queue_free)
	p.play()


## Modern IAF: the row `code` / `sub` heard from the scene point `at` (global) as it happens there: later by the sound's
## way, fainter with no floor and duller (IafFx.heard, full level to the row's near distance). Nothing 60 dB down.
func heard(code: String, sub: String, at: Vector3) -> void:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if table == null or cam == null:
		return
	var h: Vector3 = IafFx.heard(cam.global_position.distance_to(at), float(table.row(code, sub).get("min_d", 50.0)))
	if h.y > -60.0:
		far_boom(code, at, h.x, h.y, h.z, sub)


## A plain wav of resource/soundfiles on the phrase channel (FUN_004c5470(file, 0, 1) and every part of a
## radio phrase, FUN_004c5750 → FUN_005448b0): speech volume, not 3-D, queued behind the sound on channel 101
## (docs/radio.md §1). Null when the file is not shipped (silent, as in the original).
func play_phrase_wav(file: String) -> Node:
	if silenced:
		return null
	var name := file.to_lower()
	if not "." in name:
		name += ".wav"
	var s: AudioStream = table.stream_file(name) if table != null else null
	if s == null:
		return null
	if radio_off:
		return null
	played.append(name)
	var p := AudioStreamPlayer.new()
	p.set_meta("played", name)  # its clip's name (`played`'s), for the films' directors and the tests
	p.bus = SoundBuses.SPEECH
	p.stream = s
	p.volume_db = linear_to_db(maxf(radio_gain, 0.0001))
	add_child(p)
	p.finished.connect(_on_finished.bind(p))
	if _group > 0:
		p.set_meta("group", _group)
	_channel_play(101, p)
	return p


## Modern IAF (Settings.real_radio_net): the parts played from here to `open` false are one radio line (radio.gd say:
## the key clicks and the words). An `urgent` line (a wingman's "break") is said right after the line being said, ahead
## of the lines waiting: on time, and not over a transmission (docs/radio.md §5).
func phrase_group(open: bool, urgent := false) -> void:
	_urgent_at = -1
	if open and Settings.real_radio_net():
		_group_seq += 1
		_group = _group_seq
		if urgent:
			_urgent_at = _after_live()
	else:
		_group = 0


## The queue's index right after the rest of the line being said (its parts still waiting).
func _after_live() -> int:
	var q: Array = _channels.get(101, {"queue": []}).queue
	var i := 0
	while i < q.size() and q[i] is Node and is_instance_valid(q[i]) and int(q[i].get_meta("group", -1)) == _group_live:
		i += 1
	return i


## Modern IAF (Settings.real_radio_net): the flight's net off for good (the player's jet destroyed: its radio with it;
## docs/radio.md §5): the line being said stops, the queued ones go, and no new one is heard. Every other sound
## plays on.
func radio_stop() -> void:
	radio_off = true
	var ch: Dictionary = _channels.get(101, {"cur": null, "queue": []})
	for p in ch.queue + [ch.cur]:
		if p is Node and is_instance_valid(p):
			p.queue_free()
	_channels.erase(101)


## The LG warning horn on or off (a loop of our own tone: no file); the F-15E's a steady low tone, which VW SILENCE
## quiets with the others.
func gear_horn(on: bool) -> void:
	on = on and not silenced and not _hushed
	if on == (_horn != null):
		return
	if not on:
		_horn.queue_free()
		_horn = null
		return
	_horn = AudioStreamPlayer.new()
	_horn.bus = SoundBuses.SFX
	_horn.stream = tone_stream(IafFlightSounds.gear_hz(), 0.0) if _ows and not _f15c else horn_stream()
	add_child(_horn)
	_horn.play()


## Ours, the F-15I's overload warning system, warning tones and voice warnings (its definition's `ows`;
## IafFlightSounds.f15_warnings, iaf_flight::ows; docs/f15i.md §6, §6.1): the tone (900 Hz beeping at 4 or 10 Hz, or
## steady; 1600 Hz with the gear down) and one voice call at a time (TO 1F-15E-1 p. 1-39) from the warning lights and
## cautions they come with (the 3D cockpit's lamp rules, IafFlight.f15_cautions, the navigation pod's fly-ups).
var _ows := false
## The F-15C's smaller voice set in the F-15I's place (its definition's `warnings`; iaf_flight::ows Call::f15c).
var _f15c := false
var _tone: AudioStreamPlayer
var _tone_now := Vector2.ZERO
var _voice: Node
## VW SILENCE pressed (command 307, the RIC's VW SILENCE button): taken by the next frame's rule.
var vw_silence := false
## VW SILENCE's minute runs (iaf_flight::ows).
var _hushed := false
## The voice calls' lamps (IafCockpit3d's lamp rules, the power aside: the rule gates the power).
const VOICE_LAMPS := ["eng_fire_l", "eng_fire_r", "amad_fire", "burn_thru_l", "burn_thru_r"]


func _f15_warnings(st: Dictionary, inp: Dictionary, airborne: bool) -> void:
	var ck = host.get("cockpit") if host != null else null
	if ck == null:
		return
	var agl = ck.state.get("agl_ft") if ck.up("rdr_alt") else null
	var busy: bool = _voice != null and is_instance_valid(_voice) and _voice.playing
	var i := {
		"g": float(st.get("g", 1.0)),
		"allowable_g": float(ck.ows_g),
		"alpha_deg": float(st.get("aoa", 0.0)),
		"yaw_rate_dps": float(ck.state.get("yaw_rate_dps", 0.0)),
		"gear_down": bool(inp.gear_down),
		"airborne": airborne,
		"voice_busy": busy,
		"silence": vw_silence,
		"f15c": _f15c,
		"ftit_c": ck.state.get("ftit_c", PackedFloat32Array()),
		"dt": get_process_delta_time(),
	}
	vw_silence = false
	if agl != null:
		i.agl_ft = float(agl)
	if bool(ck.ufc_state.get("law", false)):
		i.law_ft = float(ck.ufc_state.get("alow_ft", 0.0))
	var c3 = host.get("cockpit_3d")
	if c3 != null:
		var lit: PackedByteArray = c3.lamps_now(PackedStringArray(VOICE_LAMPS))
		for n in lit.size():
			i[VOICE_LAMPS[n]] = lit[n] == 1
	var fl = host.get("flight")
	if fl != null:
		var p: Dictionary = fl.twin_power()
		i.power = bool(p.get("main", false)) or bool(p.get("ext_on", false)) or bool(p.get("emer_gen", false))
		i.jfs = bool(p.get("jfs_gen", false))
		var cautions: PackedStringArray = c3.jet_cautions if c3 != null else fl.f15_cautions()
		i.fuel_low = cautions.has("FUEL LOW")
		i.xfer_pump = cautions.has("XFER PUMP")
		i.bingo = cautions.has("BINGO FUEL")
	var fly := String(ck.nav.get("fly_up", ""))
	i.obstacle = fly == "OBSTACLE"
	i.tf_fail = fly == "TF FAIL"
	i.tf_auto = bool(ck.nav.get("active", false))
	var o: Dictionary = rules.f15_warnings(i)
	_hushed = o.hushed and not _f15c
	if o.bell and not vms_inhibit:
		_bell()
	# The F-15I's VW silence (docs/f15i.md §6): the tones silenced with the voice warnings.
	_warning_tone(Vector2.ZERO if vms_inhibit else Vector2(float(o.hz), float(o.rate)))
	if o.hush and busy:
		_voice.stop()
		_voice.queue_free()
		_voice = null
	if String(o.call) != "":
		_voice = _clip(String(o.call))


## The LANTIRN's bell: automatic terrain following has gone back to manual (TO 1F-15E-1 p. 1-39).
func _bell() -> void:
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = 22050
	s.data = IafFlightSounds.bell(22050.0)
	var p := AudioStreamPlayer.new()
	p.bus = SoundBuses.SFX
	p.stream = s
	p.finished.connect(p.queue_free)
	add_child(p)
	p.play()
	played.append("TF_BELL")


## A Betty clip of the sim's table by its sub code, outside Real Betty's sets (the F-15I's OWS and LAW calls): Real
## Betty's row, else the base table's (Modern IAF's own set is its base table, so its betty_rows stay empty).
func _clip(sub: String) -> Node:
	var r: Dictionary = table.betty_rows.get(sub, table.row("VOC_BBETTY", sub)) if table != null else {}
	var s: AudioStream = table.stream(r) if not r.is_empty() else null
	if silenced or s == null or vms_inhibit:
		return null
	var p := AudioStreamPlayer.new()
	p.bus = SoundBuses.SPEECH
	p.stream = s
	p.finished.connect(p.queue_free)
	add_child(p)
	p.play()
	played.append("VOC_BBETTY/" + sub)
	return p


## Modern IAF's F-15s and F-16s: the headset's Morse idents of the localizer and of the TACAN tuned
## (IafUfc.station_ident), each at its volume knob, and the F-15s' mode 4 reply tone (TO 1F-15E-1 pp. 1-121,
## 1-131, 1-132). The F-15s' ILS is heard with an ILS steer mode selected ("during ILS operation"), the F-16s'
## while its knob has it on.
var _nav_players := {}
var _nav_at := 0.0
## The tones' level under the warnings (inferred), and the reply tone, Hz (inferred).
const NAV_TONE_DB := -14.0
const REPLY_HZ := 1000.0


func _nav_tones(now: float) -> void:
	var ck = host.get("cockpit") if host != null else null
	var c3 = host.get("cockpit_3d") if host != null else null
	if ck == null or c3 == null or ck.ufc == null or ck.pcd != null:
		return
	var live: bool = ck.power >= 2
	var reply: bool = live and bool(ck.ins15.get("m4_audio", false))
	_nav_tone("REPLY", "on" if reply else "", 1.0, func(): return tone_stream(REPLY_HZ, 0.0))
	if absf(now - _nav_at) < 0.5:  # the stations twice a second
		return
	_nav_at = now
	var ils: bool = c3.ils_power()
	var vol := [c3.audio_gain("ils"), c3.audio_gain("tacan")]
	if ck.mpd != null:
		ils = ils and int(ck.hsi_mode) in [1, 3]
		var knobs: Dictionary = ck.ufc.comms_state()
		vol = [float(knobs.ils), float(knobs.tacan)]
	var base := String(host.flight.localizer()) if live and ils and vol[0] > 0.0 else ""
	_nav_tone("ILS", base, vol[0], _ident_stream.bind(base, true))
	var tcn: Dictionary = ck.ufc.tacan(ck.ufc_nav()) if live and vol[1] > 0.0 else {}
	base = "" if bool(tcn.get("aa", false)) else String(tcn.get("name", ""))
	_nav_tone("TACAN", base, vol[1], _ident_stream.bind(base, false))


## One of the headset's tones: `what` it plays ("" nothing), a new one's stream from `stream`.
func _nav_tone(id: String, what: String, vol: float, stream: Callable) -> void:
	var p: Array = _nav_players.get(id, ["", null])
	if p[0] != what or (what != "" and not is_instance_valid(p[1])):
		if is_instance_valid(p[1]):
			p[1].queue_free()
		p = [what, null]
		var s: AudioStream = stream.call() if what != "" else null
		if s != null:
			p[1] = AudioStreamPlayer.new()
			p[1].bus = SoundBuses.SPEECH
			p[1].stream = s
			add_child(p[1])
			p[1].play()
		_nav_players[id] = p
	if is_instance_valid(p[1]):
		p[1].volume_db = NAV_TONE_DB + linear_to_db(maxf(vol, 0.001))


static func _ident_stream(base: String, ils: bool) -> AudioStreamWAV:
	var data: PackedByteArray = ClassDB.class_call_static("IafUfc", "station_ident", base, ils)
	if data.is_empty():
		return null
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = 8000
	w.data = data
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_end = data.size() / 2
	return w


## The warning tone `t` (Hz, beeps a second; 0 Hz none) on, changed or off.
func _warning_tone(t: Vector2) -> void:
	t = t if not silenced else Vector2.ZERO
	if t == _tone_now:
		return
	_tone_now = t
	if _tone != null:
		_tone.queue_free()
		_tone = null
	if t.x <= 0.0:
		return
	_tone = AudioStreamPlayer.new()
	_tone.bus = SoundBuses.SFX
	_tone.stream = tone_stream(t.x, t.y)
	add_child(_tone)
	_tone.play()


## A looped tone: a square wave of `hz`, on the first half of each beep at `rate` a second (0 steady).
static func tone_stream(hz: float, rate: float) -> AudioStreamWAV:
	var mix := 22050
	# Steady: 20 whole periods of the period rounded to a sample, so the loop joins without a click; beeping: one beep,
	# the loop joining in its silent half (the horn's, unchanged).
	var p := maxi(2, roundi(mix / hz))
	var n := int(mix / rate) if rate > 0.0 else p * 20
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		var v := 0
		if rate <= 0.0:
			v = 6000 if i % p < p / 2 else -6000
		elif i < int(n * 0.5):
			v = 6000 if sin(TAU * hz * i / mix) >= 0.0 else -6000
		data.encode_s16(i * 2, v)
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = mix
	w.data = data
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_end = n
	return w


## One HORN_S of the horn, looped: a square wave of HORN_HZ the first half, silence the second.
static func horn_stream() -> AudioStreamWAV:
	return tone_stream(HORN_HZ, 1.0 / HORN_S)


## The row's volume in the cockpit or outside. An outside class of the cockpit sound model takes its outside volume
## both ways: its bus gives the cockpit's level (sound_buses.gd bus_for).
func _row_volume(r: Dictionary, inside: bool) -> float:
	if r.is_empty():
		return 1.0
	return r.vol_in if inside and SoundBuses.outside_class(r) == "" else r.vol_out


## Ours (Modern IAF): a line plays or waits on the phrase channel (the F-15I WSO's timing calls, wso.gd).
func phrase_busy() -> bool:
	var c: Dictionary = _channels.get(101, {"cur": null, "queue": []})
	return not c.queue.is_empty() or (c.cur != null and is_instance_valid(c.cur) and c.cur.playing)


## Ours (Modern IAF): `f` runs when the phrase channel reaches it, after the lines that wait, at once on an idle one: a
## radio line's subtitle shown as its voice starts (radio.gd cue_subtitle).
func phrase_cue(f: Callable) -> void:
	var c: Dictionary = _channels.get(101, {"cur": null, "queue": []})
	_channels[101] = c
	if phrase_busy():
		c.queue.append(f)
	else:
		f.call()


## Ours (Modern IAF): `f` runs as the phrase channel's `p` starts (at once if it already plays): a radio line's
## subtitle shown as its own voice starts (radio.gd cue_subtitle).
func on_start(p: Node, f: Callable) -> void:
	var c: Dictionary = _channels.get(101, {"cur": null, "queue": []})
	if c.queue.has(p):
		p.set_meta("on_start", f)
	else:
		f.call()


## Starts `p` and runs its on_start.
func _start(p: Node) -> void:
	if p.has_meta("group"):
		_group_live = int(p.get_meta("group"))  # its line has started: all of it is said
	if _channels.get(101, {}).get("cur") == p:
		_radio_rate(p)
	p.play()
	if p.has_meta("on_start"):
		var f: Callable = p.get_meta("on_start")
		if f.is_valid():
			f.call()


## Modern IAF (Settings.real_radio_net): the radio speaks at the clock's rate (the user, 2026-12-04: "if time is x4 then
## it should speak x4"). `p`, the phrase channel's part being said, plays at pitch_scale = Engine.time_scale, followed
## every frame, so the queue keeps pace with the flight's clock; its pitch rises with it (x4: two octaves).
func _radio_rate(p: Variant) -> void:
	if is_instance_valid(p) and p is AudioStreamPlayer and Settings.real_radio_net():
		p.pitch_scale = maxf(Engine.time_scale, 0.01)


## A logical channel plays one sound at a time; a new one waits for the current (UNCERTAIN: queue
## vs replace, docs/sound.md §2).
func _channel_play(ch: int, p: Node) -> void:
	# A radio call queued by the mission (a kill report) can come after the flight has left the tree: no sound then.
	if not p.is_inside_tree():
		return
	var c: Dictionary = _channels.get(ch, {"cur": null, "queue": []})
	_channels[ch] = c
	var playing: bool = c.cur != null and is_instance_valid(c.cur) and c.cur.playing
	if not playing and c.queue.is_empty():
		c.cur = p
		_start(p)
		return
	if ch == 101 and _group > 0 and _urgent_at >= 0:
		c.queue.insert(mini(_urgent_at, c.queue.size()), p)
		_urgent_at += 1
	else:
		c.queue.append(p)
	if not playing:
		# The current sound has ended and its `finished` is still to come (a key click shorter than a frame): the sound
		# that waited is next, not `p`.
		var n: int = c.queue.size()
		_next(c)
		if _urgent_at > 0:
			_urgent_at = maxi(_urgent_at - (n - c.queue.size()), 0)


## Channel `c`'s next waiting sound starts; the cues before it are called.
func _next(c: Dictionary) -> void:
	c.cur = null
	while not c.queue.is_empty():
		var n: Variant = c.queue.pop_front()
		if n is Callable:  # phrase_cue's
			if n.is_valid():
				n.call()
		elif is_instance_valid(n):
			c.cur = n
			_start(n)
			break


func _on_finished(p: Node) -> void:
	for ch in _channels:
		var c: Dictionary = _channels[ch]
		if c.cur == p:
			_next(c)
	_players3d = _players3d.filter(func(e): return e[0] != p)
	p.queue_free()


## Stops a sound started by play() (loops: the gun, the IR tones). Untyped: a one-shot frees itself when it ends, and a
## caller may still hold it; a typed Node argument would fail on the freed instance before the check below.
func stop(p) -> void:
	_stop(p)


func _stop(p) -> void:
	if p != null and is_instance_valid(p):
		p.stop()
		_players3d = _players3d.filter(func(e): return e[0] != p)
		p.queue_free()


func _looped(s: AudioStream) -> AudioStream:
	if s is AudioStreamOggVorbis:
		var o: AudioStreamOggVorbis = s.duplicate()
		o.loop = true
		return o
	var l: AudioStreamWAV = s.duplicate()
	l.loop_mode = AudioStreamWAV.LOOP_FORWARD
	l.loop_begin = 0
	var frame_bytes := (2 if l.format == AudioStreamWAV.FORMAT_16_BITS else 1) * (2 if l.stereo else 1)
	l.loop_end = l.data.size() / frame_bytes
	return l


# --- 3-D: DirectSound's distance rule, Godot's panning --------------------------------------------


func _setup_3d(p: AudioStreamPlayer3D) -> void:
	p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
	p.max_distance = 0.0
	p.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED


## Gain = min / clamp(distance, min, max) (DirectSound 3-D, rolloff 1) from the listening camera.
func _update_3d() -> void:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	var list: Array = _players3d.duplicate()
	if _engine != null and not _engine_row.is_empty():
		list.append([_engine, _engine_row])
	if _engine2 != null and _engine2.playing:
		list.append([_engine2, _engine2_row])
	if _tail != null and _tail.playing:
		list.append([_tail, _tail_row])
	for e in list:
		var p: AudioStreamPlayer3D = e[0]
		if not is_instance_valid(p):
			continue
		var r: Dictionary = e[1]
		var d := cam.global_position.distance_to(p.global_position) if cam != null else 0.0
		var gain: float = r.min_d / clampf(d, r.min_d, maxf(r.max_d, r.min_d)) if r.min_d > 0.0 else 1.0
		p.volume_db = linear_to_db(maxf(float(p.get_meta("base_volume", 1.0)) * gain, 0.0001))
