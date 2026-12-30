# The sound device goes away and comes back (modern-iaf/docs/sound.md §1.14): Godot's sound driver error while a flight
# starts opens no crash page and stays in the log, any other error does; while nothing is mixed a one-shot ends on time
# and the phrase channel moves on, and at the return the loops go on. The mix is stopped for real: the audio server's
# lock held, as no device does it.
#   IAF_DEFAULT_SETTINGS=1 godot --headless --audio-driver Dummy --path modern-iaf \
#     -s ../modern-iaf/tests/test_sound_device.gd --log-file <temp>
extends "res://../tests/godot/base.gd"

const DRIVER := "drivers/wasapi/audio_driver_wasapi.cpp"


func run() -> void:
	var s := settings()
	s.loading_step = "terrain"
	for what in ["WASAPI: GetBufferSize error", "WASAPI: Release buffer error", "WASAPI: finish_output_device error"]:
		await _raise(DRIVER, what)
		check(not s.crashed, "%s while a flight loads: no crash page" % what)
		check(what in "\n".join(s.timed_log.tail()), "%s: in the log" % what)
	for file in [DRIVER.replace("/", "\\"), "drivers/coreaudio/audio_driver_coreaudio.mm"]:
		await _raise(file, "a driver's error")
		check(not s.crashed, "%s: no crash page" % file)
	for file in ["servers/audio/audio_server.cpp", "drivers/wasapi/other.cpp", "core/io/file_access.cpp"]:
		await _raise(file, "a real error")
		check(s.crashed, "%s: the crash page" % file)
		await _dismiss()
	s.loading_step = ""

	var dev: Node = s.get_node("SoundDevice")
	var loop := _player(20.0, true)
	var long := _player(20.0, false)
	var held := _player(0.3, false)
	held.stream_paused = true
	var sounds: Node = load("res://shared/audio/flight_sounds.gd").new()
	sounds.set_process(false)
	root.add_child(sounds)
	var again := _player(1.0, false)
	var said := []
	for i in 3:
		var p := _player(0.4, false)
		p.finished.connect(func(): said.append(i))
		p.finished.connect(sounds._on_finished.bind(p))
		p.stop()
		sounds._channel_play(101, p)
	await _wait(0.2)
	check(not dev.away and said.is_empty(), "a sounding device: nothing done")

	AudioServer.lock()
	await _wait(0.8)
	var at := loop.get_playback_position()
	check(dev.away, "no mix: the device is away")
	again.stop()
	again.play()
	await _wait(0.6)
	check(again.playing, "a sound started again counts from its new start")
	await _wait(0.9)
	check(not again.playing, "it ends when its own length has passed")
	check(said == [0, 1, 2], "the phrase channel's three parts end in turn without a device (%s)" % [said])
	check(not sounds.phrase_busy(), "the phrase channel is free")
	check(loop.playing and long.playing, "a loop and a long one-shot wait for the device")
	check(is_instance_valid(held) and held.stream_paused, "a paused sound is left alone")
	check(is_equal_approx(loop.get_playback_position(), at), "the loop stands still")
	AudioServer.unlock()

	await _wait(0.5)
	check(not dev.away, "the device is back")
	check(loop.playing and loop.get_playback_position() > at, "the loop goes on")
	check("sound device: back after" in "\n".join(s.timed_log.tail()), "the log has the return")
	for n in [loop, long, held, again, sounds]:
		n.queue_free()
	await frames(1)


## `what` logged as Godot's sound driver does it: from a thread of its own.
func _raise(file: String, what: String) -> void:
	var t := Thread.new()
	var none: Array[ScriptBacktrace] = []
	var to: Logger = settings().timed_log
	t.start(func(): to._log_error("thread_func", file, 778, "", what, false, 0, none))
	t.wait_to_finish()
	await frames(2)


func _player(length: float, looped: bool) -> AudioStreamPlayer:
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = 8000
	var data := PackedByteArray()
	data.resize(int(length * 8000.0) * 2)
	w.data = data
	if looped:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_end = data.size() / 2
	var p := AudioStreamPlayer.new()
	p.stream = w
	root.add_child(p)
	p.play()
	return p


func _wait(s: float) -> void:
	await create_timer(s, true, false, true).timeout


func _dismiss() -> void:
	if root.has_node("Crash"):
		root.get_node("Crash").free()
	settings().crashed = false
	paused = false
	await frames(1)
