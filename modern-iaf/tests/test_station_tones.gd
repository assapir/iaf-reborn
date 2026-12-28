# The headset's tones (docs/sound.md §1.13): on the localizer of the jet's base, the Ra'am and the Barak hear its Morse
# identification and the tuned TACAN station's, each at its volume knob, and nothing without an ILS steer mode (the
# F-15I) or behind the runway. The F-15I's mode 4 reply: the REPLY light and, at AUDIO, its tone.
#   IAF_DEFAULT_SETTINGS=1 godot --headless --audio-driver Dummy --fixed-fps 60 --path modern-iaf \
#     -s ../modern-iaf/tests/test_station_tones.gd --log-file <temp>
extends "res://tests/test_mvp.gd"


func run() -> void:
	await require_data()
	fly_gd = load("res://flight/fly.gd")
	out = OS.get_temp_dir().path_join("modern-iaf-tones-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(out)
	var tv := await _start("hatzerim_free")
	tv.addon.rules = {}
	await _on_final(tv, "Hatzerim", 0.0)
	var c = tv.cockpit
	c.hsi_mode = 2
	await fly(tv, 1.5)
	check(_tone(tv, "ILS") == null, "F-15I: no localizer without an ILS steer mode")
	check(_tone(tv, "TACAN") != null, "F-15I: the TACAN's identification")
	c.hsi_mode = 3
	await fly(tv, 1.5)
	var p := _tone(tv, "ILS")
	check(p != null, "F-15I: the localizer's identification with ILSN")
	if p != null:
		var was := p.volume_db
		tv.cockpit_3d.clickable._system_put("ils_vol", 0.2)
		await fly(tv, 1.5)
		check(p.volume_db < was - 6.0, "F-15I: the ILS knob turns it down")
	await _reply(tv)
	await _on_final(tv, "Hatzerim", 180.0)
	await fly(tv, 1.5)
	check(_tone(tv, "ILS") == null, "F-15I: none behind the runway")
	tv = await _start("ramat_david_takeoff")
	tv.addon.rules = {}
	await _on_final(tv, "David", 0.0)
	await fly(tv, 1.5)
	check(_tone(tv, "ILS") != null and _tone(tv, "TACAN") != null, "the Barak: both identifications")
	tv.addon.result = {"pass": true}


func _reply(tv: Node) -> void:
	var ufc = tv.cockpit.ufc
	var lit := func() -> bool: return bool(tv.cockpit_3d.lamps_lit.get("m4_reply", false))
	ufc.f15_iff_switch("reply", 2)
	check(await _until(tv, lit, 25.0), "F-15I: a mode 4 reply lights REPLY")
	check(_tone(tv, "REPLY") == null, "F-15I: no tone at LIGHT")
	ufc.f15_iff_switch("reply", 1)
	check(await _until(tv, func(): return _tone(tv, "REPLY") != null, 25.0), "F-15I: AUDIO: the tone")
	ufc.f15_iff_switch("reply", 0)
	await fly(tv, 0.5)
	check(not lit.call() and _tone(tv, "REPLY") == null, "F-15I: OFF: neither")


func _tone(tv: Node, id: String) -> AudioStreamPlayer:
	var p: Array = tv.sounds._nav_players.get(id, ["", null])
	return p[1] if is_instance_valid(p[1]) and p[1].playing else null


## The jet 6 km out on the runway's course of `base`, 1,000 ft over it; `off` 180: 6 km beyond it.
func _on_final(tv: Node, base: String, off: float) -> void:
	var b: Dictionary = settings().load_ibx(settings().own_dir().path_join("iaf.ibx"))[base]
	var hdg := float(b.RunwayNumber)
	var back := deg_to_rad(hdg + 180.0 + off)
	var w := Vector3(
		float(b.LineupLocX) + sin(back) * 6000.0, float(b.LineupLocY) + cos(back) * 6000.0, float(b.LineupLocZ) + 305.0
	)
	var pos: Vector3 = tv.world_to_scene(w)
	tv.rig.position = pos
	var v := Vector3(sin(deg_to_rad(hdg)), 0.0, -cos(deg_to_rad(hdg))) * 130.0
	tv.flight.start(settings().own_dir(), tv.player.fm_section, pos, Vector3(0.0, 0.0, hdg), v, airborne_flags())
	tv.gear_down = false
	tv.throttle = 0.6
	await fly(tv, 1.0)
