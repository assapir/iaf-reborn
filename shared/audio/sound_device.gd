# The sound device goes away and comes back: headphones switched, a screen with speakers asleep
# (modern-iaf/docs/sound.md §1.14). Godot's audio driver opens the device again by itself, but mixes nothing until then,
# so every playing sound stands still: the loops and the music go on where they were, while a one-shot never ends and
# the radio's queue waits for it. While nothing is mixed this node ends each one-shot when its length has passed,
# `finished` with it, so the radio, its subtitles and the instructor keep the flight's time and no pile of old calls
# plays at the return. Both ends are in the game log. Installed by Settings, in both games.
extends Node

## No mix this long (s): the device is away. A driver mixes every 10–100 ms.
const AWAY_S := 0.5
## How often the one-shots are looked at while it is away, s.
const LOOK_S := 0.1

var away := false
var _gone_at := 0  # ms, the last mix before the device went
var _looked := 0  # ms, the last look
var _unheard := {}  # a one-shot's playback (its id: a new one at each play) -> the seconds passed unheard


func _ready() -> void:
	name = "SoundDevice"
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(not OS.has_feature("movie"))  # a film mixes with its frames, however long one takes


func _process(_delta: float) -> void:
	var since := AudioServer.get_time_since_last_mix()
	var now := Time.get_ticks_msec()
	if since < AWAY_S:
		if away:
			away = false
			_unheard.clear()
			print("sound device: back after %.1f s" % ((now - _gone_at) / 1000.0))
		return
	if not away:
		away = true
		_gone_at = now - int(since * 1000.0)
		_looked = _gone_at
		print("sound device: away, the game goes on without sound")
	if now - _looked >= LOOK_S * 1000.0:
		_end_unheard((now - _looked) / 1000.0)
		_looked = now


func _end_unheard(dt: float) -> void:
	var root := get_tree().root
	for p in (
		root.find_children("*", "AudioStreamPlayer", true, false)
		+ root.find_children("*", "AudioStreamPlayer3D", true, false)
	):
		# One that ended may have freed another.
		if not is_instance_valid(p) or not p.playing or p.stream_paused or not p.can_process() or _loops(p.stream):
			continue
		var id: int = p.get_stream_playback().get_instance_id()
		_unheard[id] = _unheard.get(id, 0.0) + dt * p.pitch_scale
		if p.get_playback_position() + _unheard[id] >= p.stream.get_length():
			_unheard.erase(id)
			p.stop()
			p.finished.emit()


static func _loops(s: AudioStream) -> bool:
	if s is AudioStreamWAV:
		return s.loop_mode != AudioStreamWAV.LOOP_DISABLED
	return s.get_length() <= 0.0 or s.get("loop") == true
