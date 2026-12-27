# Modern IAF's radio net (shared/settings.gd real_radio_net, flight_sounds.gd phrase_group and radio_stop;
# docs/radio.md §5), headless on the Sufa's weapons range. A radio line is radio.gd say's key clicks and words:
# - three wingman calls queued at the normal clock: every line is said whole;
# - a line whose click has just ended is not overtaken by a new line, nor by a cue (phrase_cue);
# - three queued, then the flight's clock 30 s ahead of the radio (as on the fast clock): every line is still said;
# - three queued, then a wingman's "break": it is said right after the line being said, whole;
# - three queued on the fast clock: the radio speaks at the clock's rate (x4), followed mid-line (x2);
# - the player's jet destroyed: the line being said stops, nothing is queued, a new call is not said.
#   IAF_DEFAULT_SETTINGS=1 godot --headless --audio-driver Dummy --path modern-iaf \
#     -s ../modern-iaf/tests/test_radio_late.gd --log-file <temp>
extends "res://../tests/godot/base.gd"

var tv: Node


func _ch() -> Dictionary:
	return tv.sounds._channels.get(101, {"cur": null, "queue": []})


func _playing() -> bool:
	var c := _ch()
	return c.cur != null and is_instance_valid(c.cur) and c.cur.playing


## The parts queued now, by their line (group): {group: count}.
func _queued() -> Dictionary:
	var out := {}
	var c := _ch()
	for n in c.queue + [c.cur]:
		if n is Node and is_instance_valid(n) and n.has_meta("group"):
			var g := int(n.get_meta("group"))
			out[g] = int(out.get(g, 0)) + 1
	return out


## The lines in the order they started (_said's).
var order: Array = []


## Waits (at most 30 s) until the phrase channel is quiet; the parts started, by their line.
func _said() -> Dictionary:
	order = []
	var seen := {}
	var started := {}
	var t0 := Time.get_ticks_msec()
	while (_playing() or not _ch().queue.is_empty()) and Time.get_ticks_msec() - t0 < 30000:
		var p = _ch().cur
		if p is Node and is_instance_valid(p) and p.has_meta("group") and not seen.has(p.get_instance_id()):
			seen[p.get_instance_id()] = true
			var g := int(p.get_meta("group"))
			started[g] = int(started.get(g, 0)) + 1
			if not g in order:
				order.append(g)
		await process_frame
	return started


func _three() -> Dictionary:
	for k in [2, 3, 4]:
		tv.radio.flight_call(k, "in_position")
	return _queued()


## `q` with the break's line `brk` as said (its part count read from `said`).
func _merge(q: Dictionary, brk: int, said: Dictionary) -> Dictionary:
	var out := q.duplicate()
	out[brk] = said.get(brk, -1)
	return out


func _whole(said: Dictionary, q: Dictionary) -> bool:
	return said.keys().all(func(g): return said[g] == q.get(g, -1))


func run() -> void:
	await require_data()
	var id := sim_mission("ramon_range")
	load("res://flight/fly.gd").prepare(id)
	tv = await start_mission(id)
	settings().mission_files_override = []
	tv.addon.result = {"pass": true}
	check(settings().real_radio_net(), "Modern IAF's radio net")
	await fly(tv, 1.0)
	await _said()
	# The normal clock: every line whole.
	var q := _three()
	var said := await _said()
	check(q.size() == 3 and said == q, "the normal clock: every line said whole (%s of %s)" % [said, q])
	# The key click over, its `finished` still to come, as another line comes: the first line's words are said first.
	tv.radio.flight_call(2, "in_position")
	var one: int = _queued().keys()[0]
	_ch().cur.stop()  # a stopped player sends no `finished`
	tv.radio.flight_call(3, "in_position")
	await _said()
	check(order.size() == 2 and order[0] == one, "a line that waits is not overtaken (%s, first %d)" % [order, one])
	# The same with a cue: it runs after the line that waits.
	tv.radio.flight_call(2, "in_position")
	_ch().cur.stop()
	var cued := [false]
	tv.sounds.phrase_cue(func(): cued[0] = true)
	check(not cued[0], "a cue waits for the line before it")
	tv.radio.flight_call(3, "in_position")  # moves the channel on
	await _said()
	check(cued[0], "then the cue runs")
	# The flight's clock 30 s ahead: no line dropped.
	q = _three()
	tv._sim_time += 30.0
	said = await _said()
	check(q.size() == 3 and said == q, "30 s late: every line still said whole (%s of %s)" % [said, q])
	# A wingman's break goes ahead of the routine calls waiting.
	q = _three()
	var first: int = q.keys().min()
	var before: Dictionary = _queued()
	tv.radio.flight_call(2, "break_left")
	var brk: int = _queued().keys().filter(func(g): return not before.has(g))[0]
	said = await _said()
	check(
		order.size() >= 2 and order[0] == first and order[1] == brk and _whole(said, _merge(q, brk, said)),
		"the break said next, whole (%s, break %d)" % [order, brk]
	)
	# The fast clock: the radio speaks at its rate, and a part being said follows a change mid-line.
	tv._set_time_factor(4)
	_three()
	var t0 := Time.get_ticks_msec()
	while (
		_playing()
		and String(_ch().cur.get_meta("played", "")).begins_with("key_")
		and Time.get_ticks_msec() - t0 < 5000
	):
		await process_frame  # a word, not a click: long enough to change the rate in
	await frames(1)
	var part: Node = _ch().cur if _playing() else null
	var x4: float = part.pitch_scale if part != null else 0.0
	tv._set_time_factor(2)
	await frames(1)
	var x2: float = part.pitch_scale if is_instance_valid(part) and part == _ch().cur and part.playing else 0.0
	await _said()
	tv._set_time_factor(1)
	check(
		is_equal_approx(x4, 4.0) and is_equal_approx(x2, 2.0),
		"the radio speaks x4, then x2 mid-line (%s, %s)" % [x4, x2]
	)
	# The jet destroyed: the radio stops and stays off.
	tv.radio.flight_call(2, "in_position")
	check(_playing(), "a call on time is said")
	tv.runtime.player_destroyed()
	await frames(2)
	check(not _playing() and _ch().queue.is_empty(), "the jet down: the line stops, nothing queued")
	var n: int = tv.sounds.played.size()
	tv.radio.flight_call(3, "in_position")
	await frames(2)
	check(tv.sounds.played.size() == n and not _playing(), "the jet down: a new call is not said")
