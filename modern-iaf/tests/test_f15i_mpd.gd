# The F-15I's display frame (docs/f15i.md §4.2, §4.3; IafMpd, shared/cockpit/f15_mpd.gd), headless: the Ra'am's
# layout names the frame; its cold jet's three displays (the left MPD, the right MPD, the MPCD) are drawn by the frame
# into the 3D screens (the ADI and the HSI too), their
# buttons click by the TO's numbering (MENU 1 / 2, a format picked), the castle switch's moves rotate the programmed
# formats and, after its press, take command (the sensor the HOTAS works). The start (powering the displays) runs at
# the test's time scale.
#   IAF_DEFAULT_SETTINGS=1 godot --headless --audio-driver Dummy --path modern-iaf \
#     -s ../modern-iaf/tests/test_f15i_mpd.gd --log-file <temp>
extends "res://tests/test_mvp.gd"


func run() -> void:
	await require_data()
	var s := settings()
	# Loaded here: a preload compiles it before the Settings autoload exists (-s).
	var F15: GDScript = load("res://shared/cockpit/f15_mpd.gd")
	fly_gd = load("res://flight/fly.gd")
	out = OS.get_temp_dir().path_join("modern-iaf-f15i-mpd-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(out)
	var lay: Dictionary = s.load_json(s.converted(s.own_cockpits).path_join("f15i/cockpit.json"))
	check(lay.get("MFD", {}).get("Frame", "") == "mpd", "the Ra'am's layout names the display frame")
	# The TO's buttons: PB1 the left side's top, counter-clockwise; PB20 the top row's left one.
	check(
		(
			[F15.pb_of(11), F15.pb_of(15), F15.pb_of(6), F15.pb_of(16), F15.pb_of(20), F15.pb_of(1)]
			== [1, 5, 6, 15, 11, 20]
		),
		"mfd.gd's buttons as the TO's PBs"
	)
	# The text's cost (modern-iaf/docs/cockpit.md §5): the display fonts have the symbols, so no string asks the system
	# for a font, and more strings than Godot's default cache holds stay shaped.
	for style in ["mono", "narrow", "hud"]:
		for sym in "°α▲▼↻":
			check(s.display_font(style).has_char(sym.unicode_at(0)), "%s in the %s font" % [sym, style])
	var font: Font = s.display_font("mono")
	var us := []
	for pass_no in 2:
		var t0 := Time.get_ticks_usec()
		for i in 1000:
			font.get_string_size("CACHE %d" % i, HORIZONTAL_ALIGNMENT_LEFT, -1, 24)
		us.append(Time.get_ticks_usec() - t0)
	check(us[1] * 3 < us[0], "1,000 strings measured again without shaping them again (%s us)" % str(us))
	var tv := await _start("f15i_ground_check")
	tv.addon.rules = {}  # unscored: the lesson's own steps are not flown
	var c: Control = tv.cockpit
	check(c.mpd != null and c.mfds.size() == 3, "the frame and its three displays")
	if c.mpd == null:
		return
	# The 3D screens show the displays' viewports, their buttons where the panel has them.
	var c3 = tv.cockpit_3d
	var names := ["MPD_L", "MPD_R", "MPCD"]
	for i in 3:
		var e = c3._screens.filter(func(x): return x[0] == c.mfds[i])
		check(e.size() == 1 and String(e[0][2].name) == names[i], "%s drawn by display %d" % [names[i], i])
		if e.size() == 1:
			var mat: StandardMaterial3D = e[0][2].material_override
			check(mat.emission_texture is ViewportTexture, "%s shows its viewport, not the blank glow" % names[i])
			check(e[0][6].size() == 20, "%s: 20 buttons to click" % names[i])
	# The full view of the left display (0) and of the right one (1) stand on the MPDs, not on the MPCD between them.
	var seen: Array = [0, 1].map(func(i): return c3.display_frame(i))
	check(
		seen[0][0].x < -0.05 and seen[1][0].x > 0.05,
		"full views on the left and right MPDs: %s %s" % [seen[0][0], seen[1][0]]
	)
	# Powered (the developer's start: the whole start), drawn: the left MPD's A/A radar (no drawing yet: the lit blank
	# display with M on PB11).
	tv._command([200, 0, 0])
	for k in 90:
		if c.up("mfd"):
			break
		await fly(tv, 1.0)
	check(c.up("mfd"), "the displays powered after the start")
	var l = c.mfds[0]
	l.trace = []
	l.queue_redraw()
	await frames(2)
	check(l.trace.any(func(op): return op[0] == "f15" and op[1] == "AA_RDR"), "the left MPD draws its A/A radar format")
	l.trace = null
	# MENU 1 by PB11 (mfd.gd's button 20, the right side's bottom), MENU 2, back, then the TSD (PB5).
	l.press(20)
	var st: Dictionary = c.mpd.state(0)
	check(st.shown == "MENU" and st.legends[0] == "ADI" and st.legends[10] == "M2", "PB11: MENU 1 (%s)" % st.legends)
	l.press(20)
	check(c.mpd.state(0).legends[18] == "DTM", "PB11 again: MENU 2")
	l.press(20)
	l.press(15)  # the left side's bottom: PB5
	check(c.mpd.state(0).shown == "TSD", "PB5: the TSD")
	# The castle: left rotates the left MPD's program; pressed, then right within 2 s takes command of the right MPD's
	# format (HSI: none); pressed, then left: the TSD's.
	c.dms(2)
	check(c.mpd.state(0).shown == "AA_RDR", "castle left: the left MPD's first programmed format")
	c.dms(4)
	c.dms(2)
	check(c.soi_format() == "FCR" and c.mpd.state(0).commanded, "castle pressed, then left: the A/A radar commanded")
	c.dms(1)
	check(c.mpd.state(2).shown == "ADI", "castle aft: the MPCD's ADI")
	# The ADI (MPCD) and the HSI (right MPD) drawn (their files, shared/cockpit/f15/): no script error in a frame.
	var mc = c.mfds[2]
	mc.trace = []
	mc.queue_redraw()
	c.mfds[1].queue_redraw()
	await frames(2)
	check(mc.trace.any(func(op): return op[0] == "f15" and op[1] == "ADI"), "the MPCD draws its ADI")
	check(c.mpd.state(1).shown == "HSI", "the right MPD's HSI")
	mc.trace = null
	c.dms(4)
	c.dms(0)
	check(c.soi_format() == "" and c.mpd.state(0).hud_cmd, "castle pressed, then forward: the HUD commanded")
	# The laser key on the commanded HUD in NAV cages the velocity vector, then frees it; the LSR button does not.
	tv.weapons.laser_button()
	var panel: Dictionary = c.hud_panel_input()
	check(panel.get("vv_caged", false) and panel.get("in_cmd", false), "IN CMD; the laser key cages the vector")
	tv.weapons.mfd_event(0x6a)
	check(c.hud_panel_input().get("vv_caged", false), "the LSR button leaves it caged")
	tv.weapons.mfd_event(0x6a)  # the laser off again: while it fires the key stops it
	tv.weapons.laser_button()
	check(not c.hud_panel_input().get("vv_caged", true), "and the key frees it")
	# EVENT (MENU 1 PB19) marks the recorder, no format; the A/G radar refused within 15 s of release (A5).
	c.mpd.press(1, 11)
	check(int(c.mpd.press(1, 19)) == -1 and c.mpd.state(1).shown == "MENU", "EVENT: a recorder mark")
	c.mpd.press(1, 11)
	c.mpd.press(1, 11)
	c.mpd.press(1, 14)
	c.mpd.set_ag_refusal(false, 10.0)
	c.dms(4)
	c.dms(3)
	check(c.mpd.state(1).shown == "AG_RDR" and not c.mpd.state(1).commanded, "A/G RDR not commanded 10 s to release")
	c.mpd.set_ag_refusal(false, -1.0)
	c.dms(4)
	c.dms(3)
	check(c.mpd.state(1).commanded, "A/G RDR commanded with no release near and the radar in A/G")
	await _formats(c)
	# The cautions (fig. 1-11): on the right MPD in three columns, the light-only ones left out; MASTER CAUTION held
	# (Ctrl + Alt + A, command 327) and the castle left move them to the left MPD.
	c.mpd.set_cautions(PackedStringArray(["L GEN", "ENGINE", "CAS YAW", "BINGO FUEL"]), false)
	var cl: Array = c.mpd.state(1).cautions
	check(
		cl.size() == 3 and cl[0] == [0, 0, "L GEN"] and cl[2] == [2, 0, "BINGO FUEL"],
		"the right MPD's cautions %s" % [cl]
	)
	tv._command([327, 1, -1])
	c.dms(2)
	tv._command([327, 0, -1])
	check(c.mpd.state(0).cautions.size() == 3 and c.mpd.state(1).cautions.is_empty(), "moved to the left MPD")
	c.mfds[0].queue_redraw()  # drawn over its format: no script error
	await frames(2)
	tv.addon.result = {"pass": true}  # not flown on: no sortie logged at the exit


## The formats' own logic (A7-A13; iaf_avionics::f15_formats): MENU 1's OWS, ENG, OWS, BIT, VTRS, DTM and the HUD
## repeater on the right MPD, their push buttons through the frame.
func _formats(c: Control) -> void:
	var f = c.mfds[1].f15
	c.mpd.press(1, 11)
	check(c.mpd.state(1).legends[15] == "OWS", "MENU 1 PB16: OWS (fig. 1-48)")
	c.mpd.press(1, 11)
	c.mpd.press(1, 11)
	c.mpd.show(1, "ENG")
	var sh: Dictionary = await _drawn(c, 1)
	check(sh.get("eng", []).size() == 5 and String(sh.eng[0].name) == "RPM%", "ENG: the five rows (fig. 1-4)")
	f.press(_osb(f, 20))
	check(bool(c.mpd.atdp(true, 0.0).on), "ENG PB20: ATDP TEST on the ground")
	f.press(_osb(f, 13))
	check(bool(c.mpd.vtrs().rcd[1]), "ENG PB13: RCD records the display")
	f.press(_osb(f, 13))
	c.mpd.show(1, "OWS")
	sh = await _drawn(c, 1)
	check(sh.has("ows") and c.mpd.ows_clear(true), "OWS: drawn, CLR with weight on wheels")
	c.mpd.show(1, "BIT")
	f.press(_osb(f, 20))
	sh = await _drawn(c, 1)
	check(bool(sh.bit.auto) and sh.bit.in_test.size() > 0, "BIT PB20: AUTO BIT, systems in test")
	f.press(_osb(f, 19))
	check(not bool(c.mpd.bit([], true, false).auto), "BIT PB19: STOP")
	c.mpd.show(1, "VTRS")
	f.press(_osb(f, 7))
	check(bool(c.mpd.vtrs().cue) and int(c.mpd.vtrs().mode) == 0, "VTRS: STBY with no record option, the cue")
	f.press(_osb(f, 2))
	f.press(_osb(f, 8))
	await frames(2)
	var titles: float = (await _drawn(c, 1)).vtrs.titles_y
	check(titles < f.pb_centre(1).y - 5.0, "VTRS: the titles clear of PB1's legend (%.1f)" % titles)
	var v: Dictionary = c.mpd.vtrs()
	check(int(v.mode) == 2 and bool(v.programmed[0]), "VTRS: LEFT MPD picked, RUN records it")
	f.press(_osb(f, 6))
	c.mpd.press(1, 11)
	c.mpd.press(1, 11)
	c.mpd.press(1, 19)
	f.press(_osb(f, 1))
	sh = await _drawn(c, 1)
	check(c.mpd.state(1).shown == "DTM" and bool(sh.dtm.busy), "DTM (MENU 2 PB19): PB1 LOAD in progress")
	c.mpd.show(1, "HUD")
	sh = await _drawn(c, 1)
	check(sh.has("hud"), "HUD: the repeater drawn")


func _drawn(c: Control, u: int) -> Dictionary:
	c.mfds[u].queue_redraw()
	await frames(2)
	return c.mfds[u].f15.shown


func _osb(f, pb: int) -> int:
	for osb in range(1, 21):
		if f.pb_of(osb) == pb:
			return osb
	return 0
