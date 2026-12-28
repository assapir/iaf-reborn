# Blackout / redout and the G warnings (docs/flight-model.md §13), for the player's own aircraft.
# Two accumulators integrate every frame (even when drawing is off):
#   B += 0.43·G·dt (≤ 24), B -= 2.5·dt (≥ 0);   R += 0.2·G·dt (clamped −3..0), R += 0.25·dt while R < 0
# Blackout (b = (B − 15)·0.125): black overlay alpha min(275·b, 255) plus a tunnel of up to 7 rings
# from radius W down to (2 − 2b)·W, 3 px narrower and 20 alpha lower each; solid black above b 0.95.
# Redout (r = (R + 1)·0.5 when R < 0): flat ARGB(−255·r, 0x7f, 0, 0) overlay. Blackout has priority.
# Voice "Over G" (cock_bty_over.wav) above the aircraft's OverGThresh at most every 4 s, and the G
# sound (cock_g_02.wav) above 6 g at most every 17 s (the latter not gated by "No blackouts").
# Whether the original overlay also covered the cockpit art is UNCERTAIN; drawn over everything.
extends Control

const SoundBuses := preload("res://shared/audio/sound_buses.gd")
const SoundTable := preload("res://shared/audio/sound_table.gd")

var g := 1.0
var over_g := false
## "No blackouts" preference: no integration or drawing (the G sound still plays).
var disabled := false
var blackout := 0.0
var redout := 0.0
## The F-15I's crew without oxygen (iaf-flight ecs.rs): 0 … 1, the tunnel from HYPOXIA_FROM to black at HYPOXIA_BLACK.
var hypoxia := 0.0
const HYPOXIA_FROM := 0.3
const HYPOXIA_BLACK := 0.95
## The smoke in the F-15s' cockpit (iaf-flight ecs.rs): 0 … 1, a haze over the cockpit's view. `smoke_shown` holds it
## for the screenshots (-1: the flight model's).
var smoke := 0.0
var smoke_shown := -1.0
const SMOKE := Color(0.62, 0.64, 0.67)
const SMOKE_NIGHT := Color(0.1, 0.105, 0.11)
const SMOKE_SHADER := preload("res://shared/cockpit/cockpit_smoke.gdshader")
var night := false
var _smoke_pane: ColorRect
var _voice_next := 0.0
var _gsound_next := 0.0
var _now := 0.0
## Voice (Betty, category V -> speech volume) and effect (SFX_G_EFFECT, category F -> effects volume)
## players on the sound buses (shared/audio/sound_buses.gd, docs/sound.md).
var _voice: AudioStreamPlayer
var _player: AudioStreamPlayer
var _table: RefCounted


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	SoundBuses.apply()
	_voice = AudioStreamPlayer.new()
	_voice.bus = SoundBuses.SPEECH
	add_child(_voice)
	_player = AudioStreamPlayer.new()
	_player.bus = SoundBuses.SFX
	add_child(_player)
	_table = SoundTable.load_table()


func _process(delta: float) -> void:
	# The original integrates the frame's real time (DAT_007d1980, timeGetTime), not the sim clock:
	# time compression (Engine.time_scale) does not speed it up.
	var dt := minf(delta / maxf(Engine.time_scale, 1e-6), 0.2)
	_now += delta
	if not disabled:
		blackout = minf(blackout + 0.43 * g * dt, 24.0)
		redout = clampf(redout + 0.2 * g * dt, -3.0, 0.0)
		blackout = maxf(blackout - 2.5 * dt, 0.0)
		if redout < 0.0:
			redout = minf(redout + 0.25 * dt, 0.0)
		if over_g and _now >= _voice_next:
			_voice_next = _now + 4.0
			_play(_voice, "cock_bty_over.wav")
	if g > 6.0 and _now >= _gsound_next:
		_gsound_next = _now + 17.0
		_play(_player, "cock_g_02.wav")
	_smoke(smoke if smoke_shown < 0.0 else smoke_shown)
	queue_redraw()


## The smoke's haze at `level`, under the blackout; its pane made at its first use.
func _smoke(level: float) -> void:
	if _smoke_pane == null:
		if level <= 0.0:
			return
		var m := ShaderMaterial.new()
		m.shader = SMOKE_SHADER
		_smoke_pane = ColorRect.new()
		_smoke_pane.material = m
		_smoke_pane.show_behind_parent = true
		_smoke_pane.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_smoke_pane)
		_smoke_pane.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_smoke_pane.visible = level > 0.001
	_smoke_pane.material.set_shader_parameter("smoke", level)
	_smoke_pane.material.set_shader_parameter("tint", SMOKE_NIGHT if night else SMOKE)


## The file through the sound table (the original's, or Modern IAF's with Extras "Extra sounds"; loaded in _ready).
func _play(player: AudioStreamPlayer, file: String) -> void:
	var s: AudioStream = _table.stream_file(file)
	if s != null:
		player.stream = s
		player.play()


func _draw() -> void:
	if disabled:
		return
	var b := maxf((blackout - 15.0) * 0.125, (hypoxia - HYPOXIA_FROM) / (HYPOXIA_BLACK - HYPOXIA_FROM))
	var r := (redout + 1.0) * 0.5 if redout < 0.0 else 0.0
	var full := Rect2(Vector2.ZERO, size)
	if b >= 0.01:
		if b > 0.95:
			draw_rect(full, Color.BLACK)
			return
		var a := mini(int(275.0 * b), 275)
		draw_rect(full, Color(0, 0, 0, mini(a, 255) / 255.0))
		# Tunnel: rings from radius W inward; the render width is the reference as in the original.
		var centre := size / 2
		var w := size.x
		var outer := w
		var inner := (2.0 - 2.0 * b) * w
		for k in 7:
			if inner < 0.0:
				break
			var alpha := clampi(a - 20 * k, 0, 255) / 255.0
			_ring(centre, outer, inner, Color(0, 0, 0, alpha))
			outer = inner
			inner -= 3.0
	elif r <= 0.01:
		var a := mini(int(-255.0 * r), 255)
		if a >= 1:
			draw_rect(full, Color8(0x7f, 0, 0, a))


func _ring(c: Vector2, outer: float, inner: float, color: Color) -> void:
	var pts := PackedVector2Array()
	var n := 24
	for i in n + 1:
		var ang := TAU * i / n
		pts.append(c + Vector2(cos(ang), sin(ang)) * outer)
	for i in range(n, -1, -1):
		var ang := TAU * i / n
		pts.append(c + Vector2(cos(ang), sin(ang)) * inner)
	draw_colored_polygon(pts, color)
