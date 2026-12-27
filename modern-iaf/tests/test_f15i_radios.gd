# The F-15I's radios (docs/f15i.md §4.5), headless: UHF 1 on the home tower and UHF 2 on the flight's preset 8 at the
# start; a line heard only on a radio tuned to its speaker (radio.gd say / hearing, IafUfc.hear), the guard receiver,
# the KY-58's cipher on a radio in the clear; the radio menu's call refused with its one line (sim_flight.gd _notice)
# and the microphone switch (command 306); UHF 2's channel knob on Alt + U / Shift + Alt + U (command 254); the TOD, the
# volume knobs, VW silence (command 307). The Sufa hears every call as before.
#   IAF_DEFAULT_SETTINGS=1 godot --headless --audio-driver Dummy --path modern-iaf \
#     -s ../modern-iaf/tests/test_f15i_radios.gd --log-file <temp>
extends "res://tests/test_mvp.gd"


func run() -> void:
	await require_data()
	fly_gd = load("res://flight/fly.gd")
	out = OS.get_temp_dir().path_join("modern-iaf-f15i-radios-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(out)
	var tv := await _start("f15i_ground_check")
	tv.addon.rules = {}  # unscored
	var c: Control = tv.cockpit
	var r: Node = tv.radio
	check(r.radios() == c.ufc and c.ufc != null, "the Ra'am's radios: its aircraft definition's `radios`")
	tv._command([200, 0, 0])
	for k in 90:
		if c.power >= 2:
			break
		await fly(tv, 1.0)
	await frames(2)
	var st: Dictionary = c.ufc.comms_state()
	check(int(st.khz1) == 251000 and int(st.khz2) == 317600, "UHF 1 on Hatzerim's tower, UHF 2 on the flight: %s" % st)
	var h: Dictionary = r.hearing("ACFT_RADIO_CHECK", ["HATZERIM"])
	check(bool(h.heard) and h.sound == "clear" and int(h.radio) == 0, "the tower heard on UHF 1: %s" % h)
	h = r.hearing("WNG_ACK", ["WNG_2"])
	check(bool(h.heard) and int(h.radio) == 1, "the wingmen heard on UHF 2 from the start: %s" % h)
	check(not bool(r.hearing("AWX_TASK", ["ALPHA"]).heard), "the Eitam (preset 6) not heard before it is tuned")
	# Shift + Alt + U twice: UHF 2 from 8 to 6, the Eitam.
	tv._command([254, -1, 0])
	tv._command([254, -1, 0])
	check(int(c.ufc.comms_state().khz2) == 236000, "Shift + Alt + U twice: UHF 2 on the Eitam")
	h = r.hearing("AWX_TASK", ["ALPHA"])
	check(bool(h.heard) and h.sound == "clear" and int(h.radio) == 1, "the Eitam heard on UHF 2, ciphered: %s" % h)
	h = r.hearing("TNK_CLEARED", ["ALPHA"])
	check(not bool(h.heard), "the tanker (preset 7) not heard: %s" % h)
	h = r.hearing("WSO_CONTACT", [])
	check(bool(h.heard), "the WSO on the intercom, never tuned away")
	# UHF 2's channel knob (Alt + U, Shift + Alt + U): 7 the tanker, then 6 again.
	tv._command([254, 0, 0])
	check(int(c.ufc.comms_state().khz2) == 264800, "Alt + U: UHF 2 on preset 7, the tanker")
	check(bool(r.hearing("TNK_CLEARED", ["ALPHA"]).heard), "the tanker heard on 7")
	check(bool(r.hearing("RAID_BALLISTIC", []).heard), "a guard broadcast heard on UHF 2's guard receiver")
	tv._command([254, -1, 0])
	check(int(c.ufc.comms_state().khz2) == 236000, "Shift + Alt + U: back on 6")
	# The tower's line not heard is said, without its voice and subtitle.
	tv._command([250, 20, 0])  # UHF 1's knob up: off the tower
	var p: Dictionary = r.say("ACFT_RADIO_CHECK", ["HATZERIM"])
	check(not bool(p.get("heard", true)) and r.said.has(p), "the tower off UHF 1: said, not heard")
	tv._command([250, 21, 0])
	# The radio menu: the Eitam's page on UHF 1 (the microphone switch forward) names why; aft, it reaches.
	var a = tv.addon
	a.page = "awacs"
	c.ufc.comm_switch(0)
	check(a._notice().contains("UHF 1"), "the Eitam not on UHF 1: %s" % a._notice())
	check(a._lines()[-2].contains("UHF 1"), "the menu's notice line: %s" % [a._lines()])
	tv._command([306, 1, 0])
	check(int(c.ufc.comms_state().tx) == 1 and a._notice() == "", "the microphone switch aft: UHF 2 reaches the Eitam")
	a.page = ""
	# The KY-58 off (MENU 2, PB10, PB1): the Eitam answers in the clear, the tanker's line is the cipher's noise;
	# ONLY keeps out the clear.
	for k in [12, 12, 40, 31]:
		tv._command([250, k, 0])
	h = r.hearing("AWX_TASK", ["ALPHA"])
	check(bool(h.heard) and h.sound == "clear", "KY-58 off: the Eitam in the clear: %s" % h)
	a.page = "awacs"
	check(a._notice() == "", "KY-58 off: the Eitam takes a call in the clear: %s" % a._notice())
	tv._command([254, 0, 0])
	h = r.hearing("TNK_CLEARED", ["ALPHA"])
	check(bool(h.heard) and h.sound == "cipher", "KY-58 off: the tanker's line is cipher noise: %s" % h)
	check(not bool(r.say("TNK_CLEARED", ["ALPHA"]).heard), "a cipher line said: no words")
	a.page = "tanker"
	check(a._notice().contains("KY-58"), "KY-58 off: the tanker's page says why: %s" % a._notice())
	a.page = ""
	tv._command([254, -1, 0])
	# The volume knobs (F15Key::Vol, 51 R1 up, 52 down) and the TOD's tones (UHF 2's submenu, PB8).
	tv._command([250, 52, 0])
	check(is_equal_approx(float(c.ufc.comms_state().uhf1), 0.9), "R1 down: UHF 1 at 0.9")
	check(float(r.hearing("ACFT_RADIO_CHECK", ["HATZERIM"]).gain) < 1.0, "the tower's line at UHF 1's level")
	c.ufc_press(18)  # DATA, then PB6: UHF 2's submenu
	c.ufc_press(14)
	check(c.ufc_press(38) == "tod", "UHF 2's TOD received from the Eitam's net")
	c.ufc_press(18)
	# VW silence: a minute without Betty and tones.
	tv._command([307, 0, 0])
	await frames(2)
	check(tv.sounds.vms_inhibit, "VW silence: the voice warnings silenced")
	tv.queue_free()
	await frames(3)
	# The Sufa: no radios, every line heard.
	tv = await _start("f16i_ground_check")
	check(tv.radio.radios() == null, "the Sufa has no Ra'am radios")
	check(tv.radio.hearing("TNK_CLEARED", ["ALPHA"]).is_empty(), "the Sufa hears every call")
	p = tv.radio.say("ACFT_RADIO_CHECK", ["RAMON"])
	check(bool(p.get("heard", true)), "the Sufa's tower line heard")
	tv.addon.page = "awacs"
	check(tv.addon._notice() == "", "the Sufa's menu: no notice")
