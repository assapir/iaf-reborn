# The F-15I's up-front controls and warnings (docs/f15i.md §4.5, §6.1), headless: the UFC's rows drawn on the 3D
# cockpit's UFC glass with its keys to click; command 250's keys work its pages (MENU, a TACAN channel entered by the
# option button, the Alt + Return chord, DATA 1's speed for the HUD, MENU 2's ILS off, UHF 1's ADF and the HSI's ADF
# symbol, MENU 1's A/P, AAI, TF and N-F, the A/P key, the NAV FLIR's polarity, the TF set clearance, UPDT SEL, the INS
# model and the PP source submenu); the
# OWS's allowable g and its tones (IafFlightSounds).
#   IAF_DEFAULT_SETTINGS=1 godot --headless --audio-driver Dummy --path modern-iaf \
#     -s ../modern-iaf/tests/test_f15i_ufc.gd --log-file <temp>
extends "res://tests/test_mvp.gd"


func run() -> void:
	await require_data()
	fly_gd = load("res://flight/fly.gd")
	out = OS.get_temp_dir().path_join("modern-iaf-f15i-ufc-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(out)
	var tv := await _start("f15i_ground_check")
	tv.addon.rules = {}  # unscored
	var c: Control = tv.cockpit
	var c3 = tv.cockpit_3d
	check(c.mpd != null and c.ufc != null, "the Ra'am has the frame and the UFC")
	check(not c3._ufc.is_empty(), "the UFC glass is drawn")
	if c3._ufc.is_empty():
		return
	var pts: Dictionary = c3._ufc[6]
	check(range(31, 41).all(func(k): return pts.has(k)), "the ten option buttons to click")
	check([0, 1, 9, 11, 12, 18, 41, 42, 45, 46].all(func(k): return pts.has(k)), "the keypad's keys to click")
	check(c.ufc15_lines().is_empty(), "dark without power")
	tv._command([200, 0, 0])
	for k in 90:
		if c.power >= 2:
			break
		await fly(tv, 1.0)
	await frames(2)
	# At GC or STORE the UFC calls up the PP source submenu (TO p. 1-126); DATA brings DATA 1 back.
	if String(c.ufc.state().f15_page) != "DATA 1":
		tv._command([250, 18, 0])
	var l: PackedStringArray = c.ufc15_lines()
	check(l.size() == 6 and l[0].length() == 20 and l[0].contains("STR"), "DATA 1: six rows, the steerpoint: %s" % l)
	tv._command([250, 12, 0])  # Alt + L: MENU
	check(c.ufc15_lines()[0].contains("LAW"), "MENU 1")
	for k in [6, 2, 32]:  # 62, PB2: the TACAN's channel
		tv._command([250, k, 0])
	check(int(c.ufc.state().tcn_chan) == 62, "TCN 62 entered by PB2")
	for k in [7, 5, 10, 2]:  # 75, then ENTR + 2: PB2 by the keyboard's chord
		tv._command([250, k, 0])
	check(int(c.ufc.state().tcn_chan) == 75, "TCN 75 entered by the ENTR chord")
	tv._command([250, 18, 0])  # Alt + Home: DATA
	tv._command([250, 33, 0])  # PB3: T on the HUD
	await frames(2)
	check(int(c.ufc_state.get("f15_speed", 0)) == 1, "DATA 1 PB3: the true airspeed on the HUD and the ADI")
	for k in [12, 12, 33]:  # MENU 2, PB3 blank: the ILS off
		tv._command([250, k, 0])
	await frames(2)
	check(not c3.ils_power(), "MENU 2's ILS off: no ILS reading")
	# UHF 1's ADF (fig. 1-41): PB5 its submenu, PB2 ADF on; 3 then PB5 tunes preset 3, Hatzerim's tower (ours).
	check(c.ufc.adf(c.ufc_nav()).is_empty(), "ADF off: no ADF bearing")
	for k in [13, 32, 3, 35]:
		tv._command([250, k, 0])
	await frames(2)
	check(c.ufc15_lines()[1].begins_with("*ADF") and bool(c.ufc.state().adf), "UHF 1 PB2: ADF on")
	var adf: Dictionary = c.ufc.adf(c.ufc_nav())
	check(String(adf.get("name", "")) == "HATZERIM", "the ADF on Hatzerim's tower: %s" % adf)
	c.mpd.show(1, "HSI")  # the right MPD's HSI draws the ADF symbol: no script error in a frame
	c.mfds[1].queue_redraw()
	await frames(2)
	# MENU 1's right column and TF / N-F (fig. 1-19), the A/P key to the autopilot, the NAV FLIR's polarity and the TF
	# set clearance to the navigation pod, MENU 2's UPDT SEL.
	var asked := []
	c.on_autopilot = func(m: int): asked.append(m)
	tv._command([250, 12, 0])  # MENU 1
	await frames(2)
	l = c.ufc15_lines()
	check(l[1].ends_with("A/P") and l[2].contains("AAI3-"), "MENU 1: A/P and the AAI: %s" % l)
	check(l[3].contains("TF") and l[3].contains("N-F"), "MENU 1: TF and N-F: %s" % l)
	tv._command([250, 43, 0])  # the A/P key
	check(asked == [1] and c.ufc.state().f15_page == "AUTOPILOT", "A/P: the autopilot engaged, its submenu: %s" % asked)
	var hot := bool(c.nav.get("black_hot", false))
	for k in [12, 37, 33]:  # MENU 1, PB7 the NAV FLIR submenu, PB3 the polarity
		tv._command([250, k, 0])
	await frames(2)
	check(bool(c.nav.get("black_hot", false)) != hot, "NAV FLIR PB3: the polarity changed")
	for k in [12, 5, 0, 0, 34]:  # MENU 1, 500 on PB4: the TF set clearance
		tv._command([250, k, 0])
	await frames(2)
	check(int(c.nav.get("scp_ft", 0)) == 500, "MENU 1 PB4: the TF set clearance 500 ft (%s)" % c.nav.get("scp_ft"))
	for k in [12, 39, 40]:  # MENU 2, PB9 UPDT SEL, PB10 OFLY
		tv._command([250, k, 0])
	check(c.ufc15_lines()[0].begins_with("OFLY "), "UPDT SEL, OFLY: %s" % c.ufc15_lines())
	# The INS model (docs/f15i.md §4.5): the Ra'am's drift data fitted, each frame's step, MN the default source (no
	# offset), MENU 2's PB4 the PP source submenu.
	check(c.ins15.has("offset") and c.ins15.has("title"), "the F-15I's INS steps each frame: %s" % c.ins15)
	check(c.ins_offset() == Vector2.ZERO and String(c.ins15.source) == "MN", "MN, GPS-aided: no offset")
	for k in [12, 12, 34]:  # MENU 2 (from UPDATE: MENU 1, MENU 2), PB4
		tv._command([250, k, 0])
	l = c.ufc15_lines()
	check(String(c.ufc.state().f15_page) == "PP SOURCE" and l[1].begins_with("*MN"), "PP SOURCE: %s" % l)
	tv._command([250, 31, 0])  # PB1: INS
	await fly(tv, 2.0)
	check(String(c.ins15.source) == "INS", "PB1: the INS's position steers")
	# The definition's 0.8 NM an hour fitted: the INS has drifted off (about 0.4 m a second).
	check(c.ins_offset().length() > 0.2, "the INS drifts: %s m" % c.ins_offset())
	c.steer_points()  # the steering's copies: no script error
	# The OWS (fig. A9-28) and its tones.
	var ag: float = ClassDB.class_call_static("IafFlightSounds", "allowable_g", 40000.0, 0.6)
	check(is_equal_approx(ag, 9.0), "light and slow: 9 g allowed")
	check(c.ows_g > 0.0 and c.ows_g <= 9.0, "the Ra'am's allowable g each frame: %.2f" % c.ows_g)
	var w = ClassDB.instantiate("IafFlightSounds")
	var o: Dictionary = w.f15_warnings({"g": 8.4, "allowable_g": 9.0, "airborne": true, "dt": 0.1})
	check(o.hz == 900.0 and o.rate == 10.0, "92 %: 900 Hz at 10 a second")
	o = w.f15_warnings({"g": 9.2, "allowable_g": 9.0, "airborne": true, "power": true, "dt": 0.1})
	check(o.call == "BTY_OVER_G", "100 %%: Over G (%s)" % o.call)
	# The voice warnings (TO 1F-15E-1 p. 1-39): one call at a time by the order, each sound table row there.
	w = ClassDB.instantiate("IafFlightSounds")
	var lit := {"eng_fire_r": true, "bingo": true, "power": true, "airborne": true, "dt": 0.1}
	var said: Array = []
	for _i in 3:
		said.append(String(w.f15_warnings(lit).call))
	check(said == ["BTY_ENGINE_FIRE_R", "BTY_BINGO_FUEL", ""], "fire then bingo, each once: %s" % [said])
	o = w.f15_warnings(lit.merged({"silence": true}))
	check(o.hush and o.call == "" and o.hz == 0.0, "VW SILENCE: hushed")
	for sub in ["BTY_OBSTACLE", "BTY_TF_FAILED", "BTY_AMAD_FIRE", "BTY_OVERTEMP_L", "BTY_BURN_THRU_R", "BTY_XFER_PUMP"]:
		var p: Node = tv.sounds._clip(sub)
		check(p != null, "a clip for %s plays" % sub)
		if p != null:
			p.queue_free()
	check(tv.sounds._betty_set == "f15e", "the Ra'am: none of the game's Betty calls (%s)" % tv.sounds._betty_set)
	tv._command([307, 0, 0])
	check(tv.sounds.vw_silence, "command 307: VW SILENCE")
	tv.addon.result = {"pass": true}
