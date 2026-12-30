# The F-15I Ra'am's radar, TSD, data link and AIFF (docs/f15i.md §4.3; research/f15i.md §10 4c, 4d), headless, on its
# Scramble air start at Hatzerim with a pair (Fly.prepare_free) and the display frame on:
# - the APG-70I's row (radar.rs F15I: 56 NM search) under the shared real FCR's controls, from the sim's override;
# - the A/A radar format (shared/cockpit/f15/aa_rdr.gd, TO fig. 1-28) on the left MPD: the F-15's mode names, PB6 steps
#   PB6 the PRF, PB8 VS in and out, PB2 the bars, fig. 1-28's APG-70 legends each at work (PRF, RGH, BCN, FS,
#   GMTR, VI, CHAN, E-1, SNIFF and FLOOD with the HUD's window 14, RCD); the wingman drawn, and the AIFF's reply;
# - the A/G radar format (ag_rdr.gd) on the left MPD: RBM with its picture, PB7 the patch (HRM);
# - the EW set from the definition's ews (the AIFF): the JTIDS knob turns the data link on, the TSD (tsd.gd) on the
#   MPCD and on a monochrome MPD draws the wingman's track, PB20 steps its range.
#   IAF_DEFAULT_SETTINGS=1 godot --headless --audio-driver Dummy --path modern-iaf \
#     -s ../modern-iaf/tests/test_f15i_radar.gd --log-file <temp>
extends "res://../tests/godot/base.gd"

var tv: Node
var c: Control
var w


func run() -> void:
	await require_data()
	var s := settings()
	s.sim_jet = "f15i"
	s.invulnerable = true
	s.mpd_frame = true
	var id := sim_mission("hatzerim_free")
	var fc := {
		"flight": 2,
		"area": "desert",
		"home": "Hatzerim",
		"seed": 7,
		"start_min": 600,
		"year": 2026,
		"start_day": 300,
		"start": "air"
	}
	check(load("res://flight/fly.gd").prepare_free(id, fc), "the Ra'am's Scramble air start")
	s.free_combat = fc
	tv = await start_mission(id)
	s.mission_files_override = []
	tv.addon.rules = {}
	tv.addon.result = {"pass": true}
	await fly(tv, 2.0)
	c = tv.cockpit
	w = tv.weapons
	check(c.mpd != null and c.mfds.size() == 3, "the display frame and its three displays")
	var lrs: Dictionary = w.radar.modes.get(w.radar.LRS, {})
	# 104 km (Weapon data Real's RADAR_KM) = 56.1 NM over the row's 56; our row starts at its largest scale, 80 NM
	# (the F-15's row 0 at 40 NM).
	check(
		absf(float(lrs.get("nm", 0.0)) - 56.0) < 0.2 and int(lrs.get("idx", 0)) == 5,
		"the APG-70I's row: search to 56 NM, starting at 80 NM (%s)" % lrs
	)
	check(not w.radar.real.is_empty(), "the real FCR's controls (the override's radar.fcr)")
	check(w.ews != null and w.ews.aiff, "the EW set from the definition: the AIFF")
	if c.mpd == null or w.ews == null:
		s.mpd_frame = false
		return
	await _aa()
	await _ag()
	await _tsd()
	s.mpd_frame = false


## The APG-70's legends of fig. 1-28, each at work (radar.rs Apg70; docs/f15i.md §4.3).
func _apg70(f) -> void:
	var ap := func() -> Dictionary: return w.radar.real.get("apg70", {})
	var hud: GDScript = load("res://shared/cockpit/hud.gd")  # loaded here: its script needs the autoloads
	var sh: Dictionary = (await _drawn(0)).get("aa", {})
	var legends: Array = sh.get("legends", [])
	for want in [
		"CHAN A1", "E-1", "E-2", "E-3", "SNIFF", "FLOOD", "RCD", "EL", "FS", "GMTR", "MED", "VI", "RGH", "VS", "BCN"
	]:
		check(legends.has(want), "fig. 1-28's %s drawn (%s)" % [want, legends])
	check(not legends.has("AZ") and not legends.has("ENTER"), "no AZ, no ENTER")
	f.press(_osb(6))
	await frames(1)
	sh = (await _drawn(0)).get("aa", {})
	check(String(ap.call().prf) == "MED" and String(sh.mode) == "RWS-M", "PB6: the PRF HI -> MED (%s)" % sh.mode)
	f.press(_osb(6))
	f.press(_osb(6))
	check(String(ap.call().prf) == "HI", "PB6 twice more: INTLV, HI")
	f.press(_osb(7))
	check(bool(ap.call().rgh), "PB7: RGH")
	f.press(_osb(7))
	f.press(_osb(8))
	await frames(1)
	sh = (await _drawn(0)).get("aa", {})
	check(bool(w.radar.real.vsr) and String(sh.mode) == "RWS-H", "PB8: VS boxed beside RWS-H (%s)" % sh.mode)
	f.press(_osb(8))
	check(not bool(w.radar.real.vsr), "PB8 again: RWS")
	var fs := int(w.radar.real.cntl[6])
	f.press(_osb(3))
	check(int(w.radar.real.cntl[6]) == fs + 1, "PB3: the frame store FS 1 -> 2")
	f.press(_osb(4))
	check(String(ap.call().gmtr) == "HI", "PB4: GMTR MED -> HI")
	f.press(_osb(5))
	check(bool(ap.call().vi), "PB5: VI")
	f.press(_osb(5))
	f.press(_osb(20))
	check(String(ap.call().chan) == "A2", "PB20: the channel A1 -> A2 (%s)" % ap.call().chan)
	f.press(_osb(18))
	check(int(ap.call().ep) == 1, "PB18: E-1")
	f.press(_osb(18))
	f.press(_osb(15))
	await fly(tv, 0.3)
	check(bool(ap.call().sniff) and not w.radar.emit, "PB15: SNIFF, not radiating")
	check(hud._apg70_cue(c.radar) == "SNIFF", "the HUD's window 14: SNIFF")
	f.press(_osb(15))
	f.press(_osb(13))
	await fly(tv, 0.3)
	check(bool(ap.call().flood) and hud._apg70_cue(c.radar) == "FLOOD", "PB13: FLOOD, the HUD's window 14")
	f.press(_osb(9))
	check(bool(ap.call().bcn) and not bool(ap.call().flood), "PB9: BCN, FLOOD off")
	f.press(_osb(9))
	f.press(_osb(12))
	await frames(1)
	sh = (await _drawn(0)).get("aa", {})
	check(c.mpd.vtrs().rcd[0] and not sh.legends.has("RCD"), "PB12: the left MPD records, its clock time for RCD")
	f.press(_osb(12))
	check(not c.mpd.vtrs().rcd[0], "PB12 again: recording stops")
	# TMS forward (record 266, command 305 p1 3): TWS's HDR halves the scan; RWS needs a bugged contact for RAM.
	w.radar_event(w.RADAR_TMS, 4)
	check(not bool(ap.call().ram), "TMS forward in RWS with nothing bugged: no RAM")
	w.radar_event(w.RADAR_TMS, 2)
	check(int(w.radar.mode) == 5, "TMS right: TWS")
	var half := float(w.radar.real.half)
	w.radar_event(w.RADAR_TMS, 4)
	check(bool(ap.call().hdr) and is_equal_approx(float(w.radar.real.half), half * 0.5), "TMS forward in TWS: HDR")
	w.radar_event(w.RADAR_TMS, 4)
	check(not bool(ap.call().hdr), "TMS forward again: HDR off")
	w.radar_event(w.RADAR_TMS, 2)
	w.radar_event(w.RADAR_TMS, 2)
	check(int(w.radar.mode) == 4 and not bool(w.radar.real.vsr), "TMS right twice: back to RWS")
	await fly(tv, 0.5)


## Display `u`'s frame redrawn; its last shown dictionary.
func _drawn(u: int) -> Dictionary:
	c.mfds[u].queue_redraw()
	await frames(2)
	return c.mfds[u].f15.shown


func _aa() -> void:
	c.mpd.show(0, "AA_RDR")
	if int(w.radar.mode) < 2:
		c.on_radar_event.call(0x2c)  # out of STBY
	await fly(tv, 1.0)
	var sh: Dictionary = (await _drawn(0)).get("aa", {})
	check(String(sh.get("mode", "")) == "RWS-H", "A/A RDR: RWS-H under PB6 (%s, mode %d)" % [sh, w.radar.mode])
	var f = c.mfds[0].f15
	var bars := int(w.radar.real.bars)
	f.press(_osb(2))  # PB2: the bars
	await frames(1)
	check(int(w.radar.real.bars) != bars, "PB2 steps the bars (%d -> %d)" % [bars, w.radar.real.bars])
	await _apg70(f)
	# The wingman 6 km ahead (behind it again each 3 s: it turns back to rejoin) until RWS lists it: drawn as a hit, and
	# an AIFF SCAN's friendly reply drawn on the format.
	for k in 6:
		_behind_wingman(6000.0)
		await fly(tv, 3.0)
		if not w.radar.contacts.is_empty():
			break
	sh = (await _drawn(0)).get("aa", {})
	check(int(sh.get("tracks", 0)) >= 1, "A/A RDR draws the wingman (%s, contacts %d)" % [sh, w.radar.contacts.size()])
	w.ews.interrogate(false)
	await fly(tv, 0.5)
	sh = (await _drawn(0)).get("aa", {})
	check(int(sh.get("replies", 0)) >= 1, "the AIFF's SCAN: the wingman's reply on the format (%s)" % sh)
	# The keys with the A/A radar commanded (the castle pressed, then left): the cursor on the wingman, TMS up bugs it,
	# TMS up again locks it (STT), TMS down drops it.
	c.dms(4)
	c.dms(2)
	check(c.soi_format() == "FCR", "the A/A radar commanded (%s)" % c.soi_format())
	if not w.radar.contacts.is_empty():
		var q: Vector2 = w.radar.contacts[0].get("scope", Vector2(0.5, 0.3))
		c.on_radar_event.call(w.RADAR_CURSOR, q)
		tv._press([221, 0, 0])
		await fly(tv, 0.5)
		check(not w.radar.real.sam.is_empty(), "TMS up: the wingman bugged")
		tv._press([221, 0, 0])
		await fly(tv, 0.5)
		check(int(w.radar.mode) == w.radar.STT, "TMS up again: STT (mode %d)" % w.radar.mode)
		sh = (await _drawn(0)).get("aa", {})
		check(
			String(sh.get("mode", "")) == "STT" and int(sh.get("tracks", 0)) == 1, "the format: STT, the lock (%s)" % sh
		)
		tv._press([221, 1, 0])
		await fly(tv, 0.5)
		check(int(w.radar.mode) != w.radar.STT, "TMS down: the lock dropped")


func _ag() -> void:
	c.on_radar_event.call(0x2b)  # A-G
	await fly(tv, 3.0)
	c.mpd.show(0, "AG_RDR")
	var sh: Dictionary = (await _drawn(0)).get("ag", {})
	check(String(sh.get("mode", "")) == "RBM", "A/G RDR: the real beam map (%s)" % sh)
	var fov := String(w.radar.real.ag.fov)
	c.mfds[0].f15.press(_osb(7))
	await fly(tv, 2.0)
	check(String(w.radar.real.ag.fov) != fov, "PB7 steps the field of view (%s -> %s)" % [fov, w.radar.real.ag.fov])
	# PB8 PVU (A4): the page, the errors settling, the designate key's accept, PB6 back to the map.
	var f = c.mfds[0].f15
	var pvu := func() -> Dictionary: return w.radar.real.apg70.pvu
	f.press(_osb(8))
	check(bool(pvu.call().on) and bool((await _drawn(0)).get("pvu", false)), "PB8: the PVU page")
	w.radar_event(w.RADAR_TMS, 0)
	check(int(pvu.call().updates) == 0, "the update waits for the errors to settle")
	check(bool(pvu.call().mn), "the MN is the source on taking the page")
	await fly(tv, 9.0)
	w.radar_event(w.RADAR_TMS, 0)
	var drift: Vector2 = c.ufc.f15_ins_vel_err()
	check(int(pvu.call().updates) == 0 and drift != Vector2.ZERO, "an MN update leaves the INS drifting")
	f.press(_osb(9))  # INS
	check(not bool(pvu.call().mn) and not bool(pvu.call().started), "PB9: the INS, waiting to be initiated")
	w.radar_event(w.RADAR_TMS, 0)  # initiate
	await fly(tv, 9.0)
	check(bool(pvu.call().settled), "the errors settled")
	var err := Vector2(pvu.call().src[1] - pvu.call().radar[1], pvu.call().src[2] - pvu.call().radar[2]).length()
	check(err > 0.5, "the INS reads off by %.2f kt" % err)
	w.radar_event(w.RADAR_TMS, 0)
	check(int(pvu.call().updates) == 1, "the full action accepts the INS update")
	await fly(tv, 0.3)
	check(c.ufc.f15_ins_vel_err() == Vector2.ZERO, "the accept takes the drift out of the INS")
	f.press(_osb(6))
	check(not bool(pvu.call().on), "PB6 PVU: back to the ground map")
	f.press(_osb(8))
	c.mpd.show(0, "TSD")
	await fly(tv, 0.3)
	check(not bool(pvu.call().on), "no display on the A/G radar: the PVU is left")
	c.mpd.show(0, "AG_RDR")
	c.on_radar_event.call(0x2b)  # back to A-A


func _tsd() -> void:
	# The JTIDS knob (system "jtids") to NORM: the data link on, the knob kept there.
	var ctl = tv.cockpit_3d.clickable
	var knob := {}
	for e in ctl._controls:
		if String(e[0].name) == "JTIDS":
			knob = e[1]
	check(not knob.is_empty(), "the JTIDS knob is a control")
	ctl.put(knob, 2.0)
	check(w.ews.link_on(), "JTIDS NORM: the data link on")
	check(is_nan(ctl._system_state(tv, "jtids", 2.0)), "the knob stays at NORM")
	await fly(tv, 2.0)
	c.mpd.show(2, "TSD")
	var sh: Dictionary = (await _drawn(2)).get("tsd", {})
	check(int(sh.get("link", 0)) >= 1, "the TSD on the MPCD: the wingman's data link track (%s)" % sh)
	c.mfds[2].f15.press(_osb(20))
	check(c.mfds[2].f15._fmt("TSD").idx == 3, "PB20 steps the range to 80 NM")
	# On a monochrome MPD: the same picture in the one ink.
	c.mpd.show(1, "TSD")
	sh = (await _drawn(1)).get("tsd", {})
	check(
		int(sh.get("link", 0)) >= 1 and c.mfds[1].f15.mono == null, "the TSD on the right MPD, the ink reset (%s)" % sh
	)
	ctl.put(knob, 0.0)
	check(not w.ews.link_on(), "JTIDS OFF: the data link off")


## The player put `dist` m behind the wingman (the AI pilot nearest the jet but itself) at its speed and heading.
func _behind_wingman(dist: float) -> void:
	var me: Vector3 = tv.flight.state().position
	var wing = null
	for p in tv.ai.pilots:
		var d: float = p.state().position.distance_to(me)
		if d > 30.0 and (wing == null or d < wing.state().position.distance_to(me)):
			wing = p
	if wing == null:
		return
	var st: Dictionary = wing.state()
	var pos: Vector3 = st.position - st.velocity.normalized() * dist
	tv.flight.start(
		settings().own_dir(), tv.player.fm_section, pos, Vector3(0, 0, float(st.heading)), st.velocity, airborne_flags()
	)
	tv.gear_down = false


## mfd.gd's button number of the TO's PB `pb`.
func _osb(pb: int) -> int:
	for osb in range(1, 21):
		if c.mfds[0].f15.pb_of(osb) == pb:
			return osb
	return 0
