# The F-15I WSO's voice (modern-iaf/flight/wso.gd, IafWso; modern-iaf/docs/research/f15i.md §3.3), headless, the
# Ra'am's Scramble in the air with Settings.wso_voice on: the WSO is in the flight (its definition's "wso"); a missile
# at the jet on the EW suite's MAW (ews.gd state) brings "Missile, twelve o'clock, break …" once; the radar's first
# contact, the bomb timing and the release come once each as the state brings them; the calls play as intercom lines,
# the WSO's clips without key clicks, with their subtitles in both languages; a timing call is dropped while the speech
# channel is busy.
#   IAF_DEFAULT_SETTINGS=1 godot --headless --audio-driver Dummy --path modern-iaf \
#     -s ../modern-iaf/tests/test_f15i_wso.gd --log-file <temp>
extends "res://../tests/godot/base.gd"


class FakeMissile:
	extends RefCounted
	var p0: Vector3
	var v: Vector3
	var t0: float

	func position(now: float) -> Vector3:
		return p0 + v * (now - t0)

	func velocity(_now: float) -> Vector3:
		return v


func run() -> void:
	await require_data()
	var s := settings()
	check(not s.wso_voice, "the WSO's voice off until approved")
	check(bool(s.airframe_def("f15i").get("wso", false)), "the Ra'am has a WSO")
	check(not s.airframe_def("f16i").get("wso", false), "the Sufa has none")
	s.language = "en"
	s.wso_voice = true
	var fc := {"flight": 2, "area": "Ramon", "home": "Hatzerim", "seed": 7, "start": "air"}
	check(load("res://flight/fly.gd").prepare_free(sim_mission("hatzerim_free"), fc), "the Ra'am's Scramble")
	s.free_combat = fc
	change_scene_to_file("res://shared/terrain/terrain_view.tscn")
	var tv: Node = null
	while tv == null or tv.get("flight") == null or tv.waiting_for_ground or tv.get("addon") == null:
		await process_frame
		tv = current_scene
	await frames(2)
	tv.addon.rules = {}  # unscored
	var wso: Node = tv.addon.get_node_or_null("Wso")
	check(wso != null, "the WSO in the Ra'am's flight")
	if wso == null:
		s.wso_voice = false
		return
	await _missile(tv, wso)
	_calls(tv, wso)
	s.wso_voice = false
	tv.queue_free()
	await frames(3)


## A missile from 8 km ahead on the MAW (as test_f15i_pods): the WSO's call from ews.gd's state, once.
func _missile(tv: Node, wso: Node) -> void:
	var w = tv.weapons
	var from: Dictionary = {}
	for u in w._units():
		if int(u.klass) in w.ews.AIRCRAFT and String(u.key) != String(w._me().get("key", "")):
			from = u
			break
	check(not from.is_empty(), "another aircraft to launch")
	var o: Dictionary = w.own()
	var m := FakeMissile.new()
	m.p0 = o.pos + o.fwd * 8000.0
	m.v = -o.fwd * 700.0
	m.t0 = w.now
	var rec := {"id": 9104, "pos": m.p0, "decoy": false, "m": m, "weapon": 570, "launcher": int(from.get("klass", 2))}
	w.rwr.launch(String(from.get("key", "")), rec)
	await fly(tv, 0.6)
	var missile: Array = wso.said.filter(func(c): return c.begins_with("WSO_MISSILE WSO_CLOCK12 WSO_BREAK_"))
	check(missile.size() == 1, "the MAW's missile called once: %s" % [wso.said])
	w.rwr.missile_end(String(from.get("key", "")), {"id": 9104, "m": m})


## The other calls from a fed state (IafWso.tick), said through the flight's radio.
func _calls(tv: Node, wso: Node) -> void:
	wso.set_process(false)
	var w = tv.weapons
	wso.now_of(w)
	w.ag_released += 1
	check(wso.now_of(w).released and not wso.now_of(w).released, "a release once")
	var said: int = wso.said.size()
	var played_from: int = tv.sounds.played.size()
	var base := {"now": 0.0, "contacts": PackedFloat64Array([11, 60.0]), "to_release": 35.0}
	wso.wso = ClassDB.instantiate("IafWso")  # a fresh rule: its first contact
	for c in wso.tick(base):
		wso.say(c)
	check(wso.said.slice(said) == ["WSO_CONTACT WSO_CLOCK2"], "the first contact: %s" % [wso.said])
	var voice: Array = tv.sounds.played.slice(played_from).filter(
		func(f): return f.begins_with("wso_") or f.begins_with("key_")
	)
	check(voice == ["wso_contact.ogg", "wso_clock02.ogg"], "intercom, no key clicks: %s" % [voice])
	base.now = 1.0
	base.to_release = 29.0
	base.missiles = PackedFloat64Array([5, 100.0])
	var calls: Array = wso.tick(base)
	check(calls.size() == 2 and calls[0].urgent and calls[1].timely, "a missile first, then the timing: %s" % [calls])
	for c in calls:
		wso.say(c)
	check(wso.said[-1] == "WSO_MISSILE WSO_CLOCK3 WSO_BREAK_RIGHT", "thirty seconds dropped behind it: %s" % [wso.said])
	base.now = 2.0
	base.released = true
	for c in wso.tick(base):
		wso.say(c)
	check(wso.said[-1] == "WSO_AWAY", "bombs away: %s" % [wso.said])
	var he: Array = tv.radio.subtitles.get("Bombs away", [])
	check(he.size() == 2 and he[1] == "חימוש שוחרר", "the Hebrew subtitle: %s" % [he])
