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
## [Sound] registry values read by FUN_004c3ac0 (defaults; the install sets none):
## PitchIntrPercent, PitchIntrShift, Ab1PitchPerc, Ab2PitchPerc. (InsideReduceVolume 0.75 is read
## too but never used.)
const PITCH_INTR_PERCENT := 0.25
const PITCH_INTR_SHIFT := 0.5
const AB1_PITCH := 0.8
const AB2_PITCH := 1.2
## Modern IAF (Settings.ab_sound_real(), modern-iaf/docs/sound.md §1.2): the burner loop plays at its own pitch, rises
## from AB_FLOOR_DB under its level over AB_RISE s with the SFX_AB_LIGHT thump, and dies away over AB_CUT s; the loop
## swapped out fades on a second player (raised cosine).
const AB_RISE := 1.5
const AB_CUT := 1.3
const AB_FLOOR_DB := -12.0
const AB_CODES := ["SFX_DRY_THRUST", "SFX_AFTERBURNER_THRUST"]
## Modern IAF (Settings.core_sound_real(), modern-iaf/docs/sound.md §1.3–§1.6): the dry loop (a recorded idle) plays at
## its own pitch at idle (DRY_IDLE_RPM) and DRY_MIL_PITCH at military, DRY_IDLE_DB under its level at idle; below idle
## (the start) its pitch follows the RPM down to DRY_MIN_PITCH and its level falls as RPM^1.5. The JFS whine spools up
## over JFS_SPOOL s from half its pitch while the start runs and winds down over JFS_STOP s once the RPM reaches
## JFS_OFF_RPM (the main generator on line); the light-off plays SFX_AB_LIGHT LIGHT_OFF_DB under its level. The
## wind loop's amplitude follows the dynamic pressure, (kcas / WIND_KT)^2, from WIND_MIN_KT, up to the row's level.
const DRY_IDLE_RPM := 0.6
const DRY_MIL_PITCH := 1.3
const DRY_MIN_PITCH := 0.3
const DRY_IDLE_DB := -6.0
const JFS_SPOOL := 10.0
const JFS_STOP := 3.0
const JFS_OFF_RPM := 0.52
const JFS_PHASES := ["starter", "crank", "light-off", "accel"]
const LIGHT_OFF_DB := -6.0
const WIND_KT := 450.0
const WIND_MIN_KT := 30.0
## MCockpitSoundEvent repeat period (DAT_0082f468 = 4.0, initialiser @446c40).
const BETTY_PERIOD := 4.0
## "Altitude" below 100 ft above the terrain with the gear handle up (FUN_0044fe30, 0x600aa8).
const ALT_WARN_FT := 100.0
const FT_PER_M := 3.281  # 0x600b34
## "Pull up": the nose below the horizon by more than 0.01° per foot above the terrain (0x600b2c).
const PULL_UP_DEG_PER_FT := 0.01
## AoA / stall warning tone while the flight model's dragX (getter 0x12, S+0x2f0) > 0.5 in the air (@449247).
const AOA_DRAG_X := 0.5
## Betty "Fuel" once below 1000 lb and once more below 500 lb (FUN_0045aa80, 0x6010b4 / 0x6010b8).
const FUEL_LOW_LB := 1000.0
const FUEL_VERY_LOW_LB := 500.0
## Gear ramp value below which the gear counts as fully down at touchdown (0x6124e0).
const GEAR_DOWN_EPS := 1e-5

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
var engine_pitch := 1.0
var _engine_last := 0.0  # param_1[10]: the last RPM or AB pitch the pitch was set from
var _engine: AudioStreamPlayer3D
var _engine_row := {}
var _tail: AudioStreamPlayer3D  # the loop swapped out, fading (ab_sound_real)
var _tail_row := {}
var _tail_fade := [0.0, 1.0]  # its age and fade time, s
var _rise := -1.0  # s since the light-off while the burner rises, else < 0
var _rise_db := AB_FLOOR_DB  # the level the rise starts from, dB under the row's
var _gain := 1.0  # the engine loop's ramp gain this frame
var _tail_gain := 1.0  # the ramp gain the tail started from
var _tail_ab := false  # the tail is the burner (a cut)
var _jfs: Node = null  # the JFS whine's player (core_sound_real)
var _jfs_spin := 0.0  # its spool, 0 stopped .. 1 at speed
var _start_phase := ""  # the start's phase last frame
var _wind: Node = null  # the wind loop's player (core_sound_real)
## Handles of the controller's loops / timers.
var _speed_brake_loop: Node = null  # ctl+0x8cc
var _aoa_loop: Node = null  # ctl+0x8c4
var _alt_timer := -1.0  # ctl+0x904: next Betty "altitude" time, < 0 = off
var _pull_timer := -1.0  # ctl+0x908: next Betty "pull up" time, < 0 = off
## Ours, Modern IAF's F-16s: the ICP's WARN RESET silenced the Real HUD's repeating "Altitude" (warn_reset) until the
## ALOW condition ends and comes again.
var _alt_reset := false
var _gaaf_on := false  # Real: the GAAF advisory holds (one "Pull up" per advisory)
## The F-35I's AUTO RECOVERY switch off (cockpit3d_controls.gd "auto_recovery"): no "Pull up" (inferred: the call is
## the automatic recovery's, the Auto-GCAS lineage of REAL_VOICE's "gaaf").
var gcas_off := false
var _real_voice := ""  # real_voice(type_code)
var _betty_set := "original"  # Real Betty: betty_set(type_code) with Modern IAF's voices loaded
var _fuel_flags := [true, true]  # engine object +0x40 / +0x44
var _was := {}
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
## Ours (radio_stop): no radio any more (the player's jet destroyed); and how late (s, the flight's clock) a queued
## phrase part may come before it goes unsaid (Settings.radio_drops_late; inferred).
var radio_off := false
const LATE_S := 3.0
## The radio lines dropped as late (a count, for the tests); the open line's group and its due time (phrase_group), the
## last group number given, and the group of the line being said.
var dropped := 0
var _group := 0
var _group_due := 0.0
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
	_real_voice = real_voice(type_code)
	table = SoundTable.load_table()
	if not table.betty_rows.is_empty():
		_betty_set = betty_set(type_code)
	# The engine rows are all of one class: the engine's player takes the first's bus (sound_buses.gd bus_for).
	var engine_bus := SoundBuses.bus_for(table.row("SFX_START_ENGINE"))
	_engine = AudioStreamPlayer3D.new()
	_engine.bus = engine_bus
	_setup_3d(_engine)
	add_child(_engine)
	_tail = AudioStreamPlayer3D.new()
	_tail.bus = engine_bus
	_setup_3d(_tail)
	add_child(_tail)


func _process(_delta: float) -> void:
	if silenced:
		return
	if engine_flight != null:
		_engine_only()
		return
	if host != null:
		var f = host.get("flight")
		if f != null:
			var st: Dictionary = f.state()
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
	_update_engine(int(st.afterburner), float(st.rpm), inside)
	if Settings.core_sound_real():
		_jfs_update(String(st.get("start_phase", "")), float(st.rpm))
		_wind_update(float(inp.get("kcas", 0.0)), inside)
	SoundBuses.set_view(inside)
	# Levers: the host changes them only when the original accepts the command.
	if _was.has("gear_down"):
		if inp.gear_down != _was.gear_down:
			play("SFX_LANDING_GEAR")  # GEV 0xe (@44d26e): gear lever, both ways
		if inp.flaps != _was.flaps and _was.flaps_state != 1:
			play("SFX_FLAPS")  # GEV 0xc (@44cc36): flaps lever while not moving
		if inp.brakes != _was.brakes:
			_speed_brake_toggle(inp.brakes, airborne)
		if airborne != _was.airborne and not airborne:
			_touchdown(float(st.gear))
	# Per frame (FUN_00448b20).
	_aoa_warning(float(st.get("drag_x", 0.0)) > AOA_DRAG_X and airborne)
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
	_fuel_warning(float(st.get("fuel_lbs", 1.0e6)))
	_was = {
		"gear_down": inp.gear_down,
		"flaps": inp.flaps,
		"flaps_state": inp.get("flaps_state", 0),
		"brakes": inp.brakes,
		"airborne": airborne
	}
	_inside = inside


var _inside := true

# --- engine (FUN_004c3e00 via FUN_004c3c10, every frame and on throttle events) -----------------


## An AI jet: the engine rule from its flight model; the unit destroyed (state 5, FUN_004a86b0 → FUN_004c4310)
## or crashed stops it.
func _engine_only() -> void:
	var st: Dictionary = engine_flight.state()
	if st.is_empty() or st.get("crashed", false) or int(engine_ent.get("state", 0)) >= 5:
		if engine_code != "":
			_engine.stop()
			_tail.stop()
			engine_code = ""
			_engine_row = {}
		return
	var inside: bool = host != null and bool(host.get("in_cockpit"))
	_update_engine(int(st.afterburner), float(st.rpm), inside)
	_update_3d()


func _update_engine(stage: int, rpm: float, inside: bool) -> void:
	var code := engine_code
	if stage < 1:
		if rpm != _engine_last:
			code = "SFX_LANDING"
			if rpm > 0.0:
				engine_pitch = (rpm + PITCH_INTR_SHIFT) * PITCH_INTR_PERCENT + 1.0
				code = "SFX_START_ENGINE"
			_engine_last = rpm
		if rpm <= 0.0:
			code = "SFX_LANDING"
	elif stage == 1:
		code = "SFX_DRY_THRUST"
		if _engine_last != AB1_PITCH:
			engine_pitch = AB1_PITCH
			_engine_last = AB1_PITCH
	elif stage == 2:
		code = "SFX_AFTERBURNER_THRUST"
		if _engine_last != AB2_PITCH:
			engine_pitch = AB2_PITCH
			_engine_last = AB2_PITCH
	var core: bool = Settings.core_sound_real() and code == "SFX_START_ENGINE"
	if core:
		engine_pitch = _dry_pitch(rpm)
	var real: bool = Settings.ab_sound_real()
	var was_ab: bool = engine_code in AB_CODES
	var is_ab: bool = code in AB_CODES
	if real and is_ab:
		engine_pitch = 1.0
	if real and was_ab and is_ab:
		# Stage 1 <-> 2: the same burner, no restart.
		engine_code = code
		_engine_row = table.row(code)
	elif code != engine_code:
		var at := 0.0
		_rise_db = AB_FLOOR_DB
		if real and is_ab and _tail.playing and _tail_ab:
			# Re-lit while the cut's tail fades: the burner goes on from where the tail is, at its level.
			at = _tail.get_playback_position()
			_rise_db = clampf(linear_to_db(maxf(_tail_level(), 0.0001)), AB_FLOOR_DB, 0.0)
		if real and was_ab != is_ab and _engine.playing:
			_start_tail(AB_CUT if was_ab else AB_RISE)
		_rise = 0.0 if real and is_ab else -1.0
		if _rise == 0.0:
			play("SFX_AB_LIGHT")
		# A new code stops the slot's sound and starts the new one (FUN_004c42a0 + FUN_004c4ea0).
		engine_code = code
		_engine.stop()
		_engine_row = table.row(code)
		var s: AudioStream = table.stream(_engine_row)
		_engine.stream = _looped(s) if s != null and _engine_row.cyclic else s
		if s != null:
			# SFX_LANDING (engine off) is landing.wav, 86 samples of near-silence; looped that short it
			# becomes an audible tone here, so it is not played (silence, as intended; docs/deviations.md).
			if code != "SFX_LANDING":
				_engine.play(at)
			played.append(code + "/None")
	_engine.pitch_scale = engine_pitch
	var gain := _dry_gain(rpm) if core else 1.0
	var dt := get_process_delta_time()
	if _rise >= 0.0:
		var k := smoothstep(0.0, AB_RISE, _rise)
		gain = db_to_linear(_rise_db * (1.0 - k))
		_rise = _rise + dt if k < 1.0 else -1.0
	_gain = gain
	_engine.set_meta("base_volume", _row_volume(_engine_row, inside) * gain)
	if _tail.playing:
		if _tail_fade[0] >= _tail_fade[1]:
			_tail.stop()
		else:
			_tail.set_meta("base_volume", _row_volume(_tail_row, inside) * _tail_level())
			_tail_fade[0] += dt


## Modern IAF's dry loop by the RPM (fraction): its own pitch at idle, DRY_MIL_PITCH at military, the RPM's share
## of idle below it.
static func _dry_pitch(rpm: float) -> float:
	if rpm < DRY_IDLE_RPM:
		return maxf(rpm / DRY_IDLE_RPM, DRY_MIN_PITCH)
	return lerpf(1.0, DRY_MIL_PITCH, minf((rpm - DRY_IDLE_RPM) / (1.0 - DRY_IDLE_RPM), 1.0))


## Modern IAF's dry loop gain: DRY_IDLE_DB at idle, 1 at military, falling as RPM^1.5 below idle.
static func _dry_gain(rpm: float) -> float:
	var k := clampf((rpm - DRY_IDLE_RPM) / (1.0 - DRY_IDLE_RPM), 0.0, 1.0)
	var g := db_to_linear(DRY_IDLE_DB * (1.0 - k))
	return g * pow(clampf(rpm / DRY_IDLE_RPM, 0.0, 1.0), 1.5) if rpm < DRY_IDLE_RPM else g


## The JFS whine (Modern IAF): spools up while the start runs below JFS_OFF_RPM, winds down after; pitch 0.5 → 1.
## The light-off (the start's "accel" phase begins): the low thump.
func _jfs_update(phase: String, rpm: float) -> void:
	if phase == "accel" and _start_phase != "accel":
		var p := play("SFX_AB_LIGHT")
		if p != null:
			p.set_meta("base_volume", float(p.get_meta("base_volume")) * db_to_linear(LIGHT_OFF_DB))
	_start_phase = phase
	var dt := get_process_delta_time()
	var on: bool = phase in JFS_PHASES and rpm < JFS_OFF_RPM
	_jfs_spin = clampf(_jfs_spin + (dt / JFS_SPOOL if on else -dt / JFS_STOP), 0.0, 1.0)
	if _jfs_spin <= 0.0:
		if _jfs != null:
			_stop(_jfs)
			_jfs = null
		return
	if _jfs == null:
		_jfs = play("SFX_JFS")
		if _jfs == null:
			return
	_jfs.pitch_scale = 0.5 + 0.5 * _jfs_spin
	_jfs.set_meta("base_volume", _row_volume(table.row("SFX_JFS"), _inside) * smoothstep(0.0, 1.0, _jfs_spin))


## The wind over the canopy (Modern IAF): the SFX_WIND loop, its amplitude as the dynamic pressure, at most the row's.
func _wind_update(kcas: float, inside: bool) -> void:
	if kcas < WIND_MIN_KT:
		if _wind != null:
			_stop(_wind)
			_wind = null
		return
	if _wind == null:
		_wind = play("SFX_WIND")
		if _wind == null:
			return
	var vol := _row_volume(table.row("SFX_WIND"), inside) * minf(pow(kcas / WIND_KT, 2.0), 1.0)
	_wind.set_meta("base_volume", vol)
	_wind.volume_db = linear_to_db(maxf(vol, 0.0001))


## The tail's gain now: its start gain under a raised-cosine fade.
func _tail_level() -> float:
	return _tail_gain * 0.5 * (1.0 + cos(PI * minf(_tail_fade[0] / _tail_fade[1], 1.0)))


## The loop playing goes on on the tail player from where it is and at its level, fading out over `fade` s.
func _start_tail(fade: float) -> void:
	_tail.stream = _engine.stream
	_tail.pitch_scale = _engine.pitch_scale
	_tail_row = _engine_row
	_tail_ab = engine_code in AB_CODES
	_tail_gain = _gain
	_tail_fade = [0.0, fade]
	_tail.set_meta("base_volume", _row_volume(_tail_row, _inside) * _tail_gain)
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


## FUN_0044fe30: `low` (below 100 ft above the terrain; ours: the MiG-29's radar altimeter danger height with
## Better radar_alt) with the gear handle up, Betty "altitude" at once and every 4 s (only on jets with Betty).
## Otherwise, diving in an air-to-ground HUD mode (pull_up), Betty "pull up" at once and every 4 s: the timer
## starts only with the gear handle up on a jet with Betty, and runs until the dive or the mode ends.
func _altitude_warning(low: bool, h_ft: float, gear_down: bool, now: float, pitch: float, mode: int) -> void:
	if low and not gear_down:
		_pull_timer = -1.0
		if betty and _alt_timer < 0.0:
			_alt_timer = now
		_alt_timer = _betty_tick(_alt_timer, "BTY_ALT", now)
		return
	_alt_timer = -1.0
	if not pull_up(h_ft, gear_down, pitch, mode):
		_pull_timer = -1.0
		return
	if betty and not gear_down and _pull_timer < 0.0:
		_pull_timer = now
	_pull_timer = _betty_tick(_pull_timer, "BTY_PULL_UP", now)


## The Real HUD's dive and height calls (REAL_VOICE): "Altitude" (F-16) every 4 s while CARA ALOW holds, "Pull up"
## once when the GAAF advisory starts (the aural message plays to its end and comes again on the next advisory).
func _real_warning(voice: String, h_ft: float, st: Dictionary, inp: Dictionary, now: float) -> void:
	_pull_timer = -1.0
	var vs := float(st.get("vs_fpm", 0.0))
	# The ALOW height: the DED's ALOW page in Modern IAF (cockpit.gd ufc), gaaf.rs's 300 ft otherwise.
	var ck = host.get("cockpit") if host != null else null
	var alow := float(ck.state.get("alow_ft", 300.0)) if ck != null else 300.0
	# The CARA's height only with its RDR ALT switch on (cockpit.up; always on in the original game): off, neither
	# voice speaks, as the HUD's R row and break X go (hud.gd).
	var cara = h_ft if ck == null or ck.up("rdr_alt") else null
	if voice == "f16" and ClassDB.class_call_static("IafRealHud", "alow", cara, vs, inp.gear_down, alow):
		if _alt_timer < 0.0:
			_alt_timer = now
		if not _alt_reset:
			_alt_timer = _betty_tick(_alt_timer, "BTY_ALT", now)
	else:
		_alt_timer = -1.0
		_alt_reset = false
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
	if g and not _gaaf_on:
		play("VOC_BBETTY", "BTY_PULL_UP")
	_gaaf_on = g


## The F-16 ICP's WARN RESET (terrain_view.gd command 252): the repeating "Altitude" stops until its condition comes
## again (T.O. GR1F-16CJ-1 page 1-145: WARN RESET resets the voice warnings for subsequent activation).
func warn_reset() -> void:
	_alt_reset = _alt_timer >= 0.0


## MCockpitSoundEvent (vtbl 0x600ce8): plays the Betty call when its time `t` has come; returns the next time.
func _betty_tick(t: float, sub: String, now: float) -> float:
	if t >= 0.0 and now >= t:
		play("VOC_BBETTY", sub)
		t += BETTY_PERIOD
		if t <= now:
			t = now + BETTY_PERIOD
	return t


## FUN_0044fe30's pull-up rule (also the HUD break X, S+0x1024): outside the "altitude" case (below
## 100 ft with the gear handle up), the nose below the horizon (0x600ae0 = 0) by more than h_ft·0.01
## degrees in HUD mode 4 (A-G gun), 5 or 6 (bombs). The gear handle does not matter here.
static func pull_up(h_ft: float, gear_down: bool, pitch_deg: float, hud_mode: int) -> bool:
	if h_ft < ALT_WARN_FT and not gear_down:
		return false
	return hud_mode in [4, 5, 6] and pitch_deg < 0.0 and -pitch_deg > h_ft * PULL_UP_DEG_PER_FT


## FUN_0045aa80 (every fuel update): Betty "fuel" once between 1000 and 500 lb, and once below 500.
func _fuel_warning(lbs: float) -> void:
	if lbs < FUEL_LOW_LB and lbs > FUEL_VERY_LOW_LB and _fuel_flags[0]:
		play("VOC_BBETTY", "BTY_FUEL")
		_fuel_flags[0] = false
	if lbs < FUEL_VERY_LOW_LB and _fuel_flags[1]:
		play("VOC_BBETTY", "BTY_FUEL")
		_fuel_flags[0] = false
		_fuel_flags[1] = false


## FUN_005bb9f0 @5bbd1e: touchdown with the landing check passed (a failed one is a crash). Gear
## fully down: SFX_TOUCHDOWN; belly: SFX_SCREECH only on a runway.
func _touchdown(gear: float) -> void:
	if absf(gear) < GEAR_DOWN_EPS:
		play("SFX_TOUCHDOWN")
	elif on_runway:
		play("SFX_SCREECH")


## Destroyed (unit state 5 -> FUN_004a86b0): the explosion effect of an aircraft (FUN_0059df20,
## classes 1/2/3/0x1c -> SFX_AIRCRAFT_EXPLODED, 3-D at the jet) and the object's sounds stop
## (FUN_004c4310). The controller's loops end with the player.
func _crash() -> void:
	_crashed = true
	_engine.stop()
	_tail.stop()
	engine_code = ""
	for h in [_speed_brake_loop, _aoa_loop, _jfs, _wind]:
		if h != null:
			_stop(h)
	_speed_brake_loop = null
	_aoa_loop = null
	_jfs = null
	_wind = null
	_alt_timer = -1.0
	_pull_timer = -1.0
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
		p.set_meta("due", _group_due)
	_channel_play(101, p)
	return p


## Ours (Settings.radio_drops_late): the sim time now (the host's flight clock; 0 without one).
func _now() -> float:
	return float(host.get("_sim_time")) if host != null and host.get("_sim_time") != null else 0.0


## The seconds of speech ahead of a new phrase part on the phrase channel: what is left of the one playing and every
## one queued. A part's turn is due that long after it is queued, on the flight's clock.
func _phrase_backlog() -> float:
	var c: Dictionary = _channels.get(101, {"cur": null, "queue": []})
	var t := 0.0
	if c.cur != null and is_instance_valid(c.cur) and c.cur.playing and c.cur.stream != null:
		t += maxf(c.cur.stream.get_length() - c.cur.get_playback_position(), 0.0)
	for n in c.queue:
		if n is AudioStreamPlayer and is_instance_valid(n) and n.stream != null:
			t += n.stream.get_length()
	return t


## Ours (Settings.radio_drops_late): the parts played from here to `open` false are one radio line (radio.gd say: the
## key clicks and the words), said whole or not at all; its turn is due after the speech queued ahead of it. Lines
## played outside one (the instructor's clips, the gaps of an exchange) are never dropped.
## An `urgent` line (a wingman's "break") goes ahead of the lines waiting, right after the one being said.
func phrase_group(open: bool, urgent := false) -> void:
	_urgent_at = -1
	if open and Settings.radio_drops_late():
		_group_seq += 1
		_group = _group_seq
		_group_due = _now() + _phrase_backlog()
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


## Ours (Settings.radio_drops_late): the line whose first part is `p` comes too late to be said (its turn LATE_S past
## its due time on the flight's clock: the clock ran on fast while the radio talked). A line already started plays on.
func _late(p: Node) -> bool:
	return (
		p.has_meta("due") and int(p.get_meta("group", -1)) != _group_live and _now() - float(p.get_meta("due")) > LATE_S
	)


## Ours (Settings.radio_drops_late): the radio off for good (the player's jet destroyed): the line being said stops,
## the queued ones go, and no new one is heard. Every other sound plays on.
func radio_stop() -> void:
	radio_off = true
	var ch: Dictionary = _channels.get(101, {"cur": null, "queue": []})
	for p in ch.queue + [ch.cur]:
		if p is Node and is_instance_valid(p):
			p.queue_free()
	_channels.erase(101)


## The LG warning horn on or off (a loop of our own tone: no file).
func gear_horn(on: bool) -> void:
	on = on and not silenced
	if on == (_horn != null):
		return
	if not on:
		_horn.queue_free()
		_horn = null
		return
	_horn = AudioStreamPlayer.new()
	_horn.bus = SoundBuses.SFX
	_horn.stream = horn_stream()
	add_child(_horn)
	_horn.play()


## One HORN_S of the horn, looped: a square wave of HORN_HZ the first half, silence the second.
static func horn_stream() -> AudioStreamWAV:
	var rate := 22050
	var n := int(rate * HORN_S)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		var v := 0
		if i < int(n * 0.5):
			v = 6000 if sin(TAU * HORN_HZ * i / rate) >= 0.0 else -6000
		data.encode_s16(i * 2, v)
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.data = data
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_end = n
	return w


## The row's volume in the cockpit or outside. An outside class of the cockpit sound model takes its outside volume
## both ways: its bus gives the cockpit's level (sound_buses.gd bus_for).
func _row_volume(r: Dictionary, inside: bool) -> float:
	if r.is_empty():
		return 1.0
	return r.vol_in if inside and SoundBuses.outside_class(r) == "" else r.vol_out


## Ours (Modern IAF): `f` runs when the phrase channel reaches it, at once on an idle one: a radio line's subtitle
## shown as its voice starts (radio.gd cue_subtitle).
func phrase_cue(f: Callable) -> void:
	var c: Dictionary = _channels.get(101, {"cur": null, "queue": []})
	_channels[101] = c
	if c.cur != null and is_instance_valid(c.cur) and c.cur.playing:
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
	p.play()
	if p.has_meta("on_start"):
		var f: Callable = p.get_meta("on_start")
		if f.is_valid():
			f.call()


## A logical channel plays one sound at a time; a new one waits for the current (UNCERTAIN: queue
## vs replace, docs/sound.md §2).
func _channel_play(ch: int, p: Node) -> void:
	# A radio call queued by the mission (a kill report) can come after the flight has left the tree: no sound then.
	if not p.is_inside_tree():
		return
	var c: Dictionary = _channels.get(ch, {"cur": null, "queue": []})
	_channels[ch] = c
	if c.cur != null and is_instance_valid(c.cur) and c.cur.playing:
		if ch == 101 and _group > 0 and _urgent_at >= 0:
			c.queue.insert(mini(_urgent_at, c.queue.size()), p)
			_urgent_at += 1
		else:
			c.queue.append(p)
	else:
		c.cur = p
		_start(p)


func _on_finished(p: Node) -> void:
	for ch in _channels:
		var c: Dictionary = _channels[ch]
		if c.cur == p:
			c.cur = null
			while not c.queue.is_empty():
				var n: Variant = c.queue.pop_front()
				if n is Callable:  # phrase_cue's
					if n.is_valid():
						n.call()
				elif is_instance_valid(n):
					if _late(n):
						# A line the clock overtook goes unsaid, whole (its subtitle with it).
						var g := int(n.get_meta("group"))
						n.queue_free()
						while not c.queue.is_empty() and c.queue[0] is Node and is_instance_valid(c.queue[0]):
							if int(c.queue[0].get_meta("group", -1)) != g:
								break
							c.queue.pop_front().queue_free()
						dropped += 1
						continue
					c.cur = n
					_start(n)
					break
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
