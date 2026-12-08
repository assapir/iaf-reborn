# IAF_AI_CHECK=1: flight_sounds.gd's per-frame rules as they were in GDScript before their move to Rust
# (IafFlightSounds, crates/iaf-flight/src/sound_rules.rs), with the same state; flight_sounds.gd calls each beside the
# Rust one on the same inputs and counts rule "sound" through ai_oracle.gd's OldModel.count. Playing a sound is
# recorded as a result bit (the Rust API's), not played.
extends RefCounted

const Oracle := preload("res://../tests/godot/ai_oracle.gd")
const AB_CODES := ["SFX_DRY_THRUST", "SFX_AFTERBURNER_THRUST"]
const PITCH_INTR_PERCENT := 0.25
const PITCH_INTR_SHIFT := 0.5
const AB1_PITCH := 0.8
const AB2_PITCH := 1.2
const AB_RISE := 1.5
const AB_CUT := 1.3
const AB_FLOOR_DB := -12.0
const DRY_IDLE_RPM := 0.6
const DRY_MIL_PITCH := 1.3
const DRY_MIN_PITCH := 0.3
const DRY_IDLE_DB := -6.0
const JFS_SPOOL := 10.0
const JFS_STOP := 3.0
const JFS_OFF_RPM := 0.52
const JFS_PHASES := ["starter", "crank", "light-off", "accel"]
const WIND_KT := 450.0
const WIND_MIN_KT := 30.0
const BETTY_PERIOD := 4.0
const ALT_WARN_FT := 100.0
const PULL_UP_DEG_PER_FT := 0.01
const AOA_DRAG_X := 0.5
const FUEL_LOW_LB := 1000.0
const FUEL_VERY_LOW_LB := 500.0
const GEAR_DOWN_EPS := 1e-5

var betty := true
var engine_code := ""
var engine_pitch := 1.0
var _engine_last := 0.0
var _tail_fade := [0.0, 1.0]
var _rise := -1.0
var _rise_db := AB_FLOOR_DB
var _gain := 1.0
var _tail_gain := 1.0
var _tail_ab := false
var _jfs_spin := 0.0
var _start_phase := ""
var _alt_timer := -1.0
var _pull_timer := -1.0
var _alt_reset := false
var _gaaf_on := false
var _fuel_flags := [true, true]
var _was := {}


## Counts `got` == `old` for rule "sound". A float may differ in its last bits where it went through cos / exp: the
## Godot binary's C runtime and Rust's give the transcendental functions' last bit differently (seen on Windows:
## 0.2191769344416 both ways, unequal), so floats agree within 1e-12 of their size; everything else exactly.
static func same(what: String, got: Variant, old: Variant) -> void:
	var ok: bool = typeof(got) == typeof(old) and got == old
	if not ok and got is float and old is float:
		ok = absf(got - old) <= 1e-12 * maxf(1.0, absf(old))
	Oracle.OldModel.count(
		"sound",
		ok,
		"%s: rust %.20f old %.20f" % [what, got, old] if got is float else "%s: rust %s old %s" % [what, got, old]
	)


## _update_engine's rule as it was; `playing` bit 1 the engine player, 2 the tail. Returns the IafFlightSounds bits.
func engine(stage: int, rpm: float, core_real: bool, ab_real: bool, playing: int, dt: float) -> int:
	var out := 0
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
	var core: bool = core_real and code == "SFX_START_ENGINE"
	if core:
		engine_pitch = _dry_pitch(rpm)
	var real: bool = ab_real
	var was_ab: bool = engine_code in AB_CODES
	var is_ab: bool = code in AB_CODES
	if real and is_ab:
		engine_pitch = 1.0
	if real and was_ab and is_ab:
		engine_code = code
		out |= 1
	elif code != engine_code:
		_rise_db = AB_FLOOR_DB
		if real and is_ab and playing & 2 and _tail_ab:
			out |= 4
			_rise_db = clampf(linear_to_db(maxf(_tail_level(), 0.0001)), AB_FLOOR_DB, 0.0)
		if real and was_ab != is_ab and playing & 1:
			out |= 8
			_tail_ab = engine_code in AB_CODES
			_tail_gain = _gain
			_tail_fade = [0.0, AB_CUT if was_ab else AB_RISE]
		_rise = 0.0 if real and is_ab else -1.0
		if _rise == 0.0:
			out |= 16
		engine_code = code
		out |= 2
	var gain := _dry_gain(rpm) if core else 1.0
	if _rise >= 0.0:
		var k := smoothstep(0.0, AB_RISE, _rise)
		gain = db_to_linear(_rise_db * (1.0 - k))
		_rise = _rise + dt if k < 1.0 else -1.0
	_gain = gain
	return out


## The tail's part of _update_engine (while it plays): its level, or -1 to stop it.
func tail(dt: float) -> float:
	if _tail_fade[0] >= _tail_fade[1]:
		return -1.0
	var l := _tail_level()
	_tail_fade[0] += dt
	return l


func _tail_level() -> float:
	return _tail_gain * 0.5 * (1.0 + cos(PI * minf(_tail_fade[0] / _tail_fade[1], 1.0)))


static func _dry_pitch(rpm: float) -> float:
	if rpm < DRY_IDLE_RPM:
		return maxf(rpm / DRY_IDLE_RPM, DRY_MIN_PITCH)
	return lerpf(1.0, DRY_MIL_PITCH, minf((rpm - DRY_IDLE_RPM) / (1.0 - DRY_IDLE_RPM), 1.0))


static func _dry_gain(rpm: float) -> float:
	var k := clampf((rpm - DRY_IDLE_RPM) / (1.0 - DRY_IDLE_RPM), 0.0, 1.0)
	var g := db_to_linear(DRY_IDLE_DB * (1.0 - k))
	return g * pow(clampf(rpm / DRY_IDLE_RPM, 0.0, 1.0), 1.5) if rpm < DRY_IDLE_RPM else g


func jfs_light(phase: String) -> bool:
	var light := phase == "accel" and _start_phase != "accel"
	_start_phase = phase
	return light


func jfs(phase: String, rpm: float, dt: float) -> float:
	var on: bool = phase in JFS_PHASES and rpm < JFS_OFF_RPM
	_jfs_spin = clampf(_jfs_spin + (dt / JFS_SPOOL if on else -dt / JFS_STOP), 0.0, 1.0)
	return _jfs_spin


static func wind(kcas: float) -> float:
	return -1.0 if kcas < WIND_MIN_KT else minf(pow(kcas / WIND_KT, 2.0), 1.0)


static func aoa(drag_x: float, airborne: bool) -> bool:
	return drag_x > AOA_DRAG_X and airborne


static func touchdown(gear: float, on_runway: bool) -> int:
	if absf(gear) < GEAR_DOWN_EPS:
		return 1
	return 2 if on_runway else 0


static func pull_up(h_ft: float, gear_down: bool, pitch_deg: float, hud_mode: int) -> bool:
	if h_ft < ALT_WARN_FT and not gear_down:
		return false
	return hud_mode in [4, 5, 6] and pitch_deg < 0.0 and -pitch_deg > h_ft * PULL_UP_DEG_PER_FT


func levers(gear_down: bool, flaps: float, flaps_state: int, brakes: bool, airborne: bool) -> int:
	var out := 0
	if _was.has("gear_down"):
		if gear_down != _was.gear_down:
			out |= 1
		if flaps != _was.flaps and _was.flaps_state != 1:
			out |= 2
		if brakes != _was.brakes:
			out |= 4
		if airborne != _was.airborne and not airborne:
			out |= 8
	_was = {"gear_down": gear_down, "flaps": flaps, "flaps_state": flaps_state, "brakes": brakes, "airborne": airborne}
	return out


func altitude(low: bool, h_ft: float, gear_down: bool, now: float, pitch: float, mode: int) -> int:
	if low and not gear_down:
		_pull_timer = -1.0
		if betty and _alt_timer < 0.0:
			_alt_timer = now
		var t := _betty_tick(_alt_timer, now)
		_alt_timer = t[0]
		return 1 if t[1] else 0
	_alt_timer = -1.0
	if not pull_up(h_ft, gear_down, pitch, mode):
		_pull_timer = -1.0
		return 0
	if betty and not gear_down and _pull_timer < 0.0:
		_pull_timer = now
	var p := _betty_tick(_pull_timer, now)
	_pull_timer = p[0]
	return 2 if p[1] else 0


func real_warning(alow: bool, gaaf: bool, now: float) -> int:
	var out := 0
	_pull_timer = -1.0
	if alow:
		if _alt_timer < 0.0:
			_alt_timer = now
		if not _alt_reset:
			var t := _betty_tick(_alt_timer, now)
			_alt_timer = t[0]
			out |= 1 if t[1] else 0
	else:
		_alt_timer = -1.0
		_alt_reset = false
	if gaaf and not _gaaf_on:
		out |= 2
	_gaaf_on = gaaf
	return out


func warn_reset() -> void:
	_alt_reset = _alt_timer >= 0.0


func crash() -> void:
	engine_code = ""
	_alt_timer = -1.0
	_pull_timer = -1.0


## [the next time, played].
static func _betty_tick(t: float, now: float) -> Array:
	var played := false
	if t >= 0.0 and now >= t:
		played = true
		t += BETTY_PERIOD
		if t <= now:
			t = now + BETTY_PERIOD
	return [t, played]


func fuel(lbs: float) -> bool:
	var play := false
	if lbs < FUEL_LOW_LB and lbs > FUEL_VERY_LOW_LB and _fuel_flags[0]:
		play = true
		_fuel_flags[0] = false
	if lbs < FUEL_VERY_LOW_LB and _fuel_flags[1]:
		play = true
		_fuel_flags[0] = false
		_fuel_flags[1] = false
	return play
