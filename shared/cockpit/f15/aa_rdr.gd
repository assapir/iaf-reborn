# Ours (docs/f15i.md §4.3): the F-15I's A/A radar format, drawn by the display frame (f15_mpd.gd) in its 132 × 132 MFD
# px. The layout is TO 1F-15E-1 fig. 1-28's (take command formats): a B-scope with three range lines and three azimuth
# lines, the horizon line, the acquisition cursor, the closure caret on the right (`950>`), the bars and PRF at the
# bottom left (`HI`), the ground speed (`G-380`) and true airspeed (`T376`) over the bottom row, and the figure's
# legends where it puts them: CHAN (PB20), E-1 / E-2 / E-3 (PB18 to PB16), SNIFF (PB15), FLOOD (PB13), RCD (PB12), EL
# (PB2), FS (PB3), GMTR (PB4), VI (PB5), RWS-H (PB6), RGH (PB7), VS (PB8), BCN (PB9); a selected mode boxed (the TO's
# rule for mode legends: "the mode selected becomes boxed"). The symbols are the F-15's VSD's (docs/real-mfd.md "VSD"):
# search hits small filled rectangles (older frames of the frame store dimmer), a TWS track a filled square with a
# short heading line, the designated target or the lock a hollow square with a long one, the steerpoint a triangle with
# its number, the altitude coverage on the left edge, the range scale top right, IFF replies a circle (a friend) or a
# diamond, a jammer's or a same-channel radar's strobe dashed, the tanker's beacon two bars (inferred). The radar is
# the shared real FCR (radar.rs, the Ra'am's row F15I with its APG-70 controls; docs/radar.md §9) under the F-15's
# names (IafRadar.f15_mode). Not drawn: ENTER (PB10; TO 1F-15E-1 names no radar ENTER, the format is TO 1F-15E-34's)
# and the VS under E-3 (no source says what it shows).
extends RefCounted

const Radar := preload("res://shared/weapons/radar.gd")
const Mfd := preload("res://shared/cockpit/mfd.gd")
## The scope (MFD px): inside the side legends, over the bottom row's two text lines.
var scope := Rect2(18, 13, 96, 98)
const SMALL := 5.0
## The right side's vertical legends end here, clear of the bezel's lip (MFD px).
const RIGHT := 126.5
## The APG-70's push buttons and their presses (radar.rs apg70_press).
const PRESS := {6: "prf", 7: "rgh", 9: "bcn", 4: "gmtr", 5: "vi", 13: "flood", 18: "e1", 17: "e2", 16: "e3", 20: "chan"}


## A place on the real FCR's scope (0..1 across ±60°, up the range or VSR closure) in MFD px.
func place(q: Vector2) -> Vector2:
	return Vector2(scope.position.x + scope.size.x * q.x, scope.end.y - scope.size.y * q.y)


## A world point's place (its bearing off the nose across ±60° and its slant range over `nm`).
func world_place(pos: Vector3, own: Vector3, heading: float, nm: float) -> Vector2:
	var az := wrapf(atan2(pos.x - own.x, pos.y - own.y) - heading, -PI, PI)
	return place(Vector2(0.5 + az / (TAU / 3.0), (pos - own).length() / (nm * 1851.8744)))


func draw(d) -> void:
	var col: Color = d.ink()
	var r: Dictionary = d.cockpit.radar
	var real: Dictionary = r.get("real", {})
	var mode := int(r.get("mode", 0))
	var nm: float = Mfd.RADAR_RANGES[clampi(int(r.get("idx", 1)), 1, 6) - 1]
	var name: String = ClassDB.class_call_static(
		"IafRadar", "f15_mode", mode, bool(real.get("vsr", false)), int(real.get("acm", 0))
	)
	var vsr: bool = mode == 4 and bool(real.get("vsr", false))
	var ap: Dictionary = real.get("apg70", {})
	var search: bool = mode in [4, 5] and not real.is_empty()
	# PB6 the mode with its PRF (`RWS-H`; in VS the search's, as fig. 1-28 shows it beside the boxed VS).
	var legend: String = "RWS" if vsr else name
	if search and not ap.is_empty():
		legend += "-" + String(ap.prf_name).left(1)
	_mode(d, legend)
	var shown := [legend]
	if search and not ap.is_empty():
		shown += _apg70_legends(d, ap, real, vsr, mode)
	# The ground speed and true airspeed over PB6 and PB10.
	var st: Dictionary = d.cockpit.state
	var foot := scope.end.y + 9.0
	d.text(Vector2(scope.position.x + 2.0, foot), "G-%d" % roundi(float(st.get("ground_kt", 0.0))), SMALL, col)
	var tas := "T%d" % roundi(float(st.get("tas_kt", 0.0)))
	d.text(Vector2(scope.end.x - 2.0 - d.text_width(tas, SMALL), foot), tas, SMALL, col)
	d.shown["aa"] = {"mode": legend, "tracks": 0, "replies": 0, "legends": shown, "beacons": 0}
	if mode <= 1 or mode >= 7:
		d.text(Vector2(0, 64), "STBY" if mode == 1 else ("A/G" if mode >= 7 else "OFF"), 7.0, col, 1, 132.0)
		return
	# The grid: three range lines and three azimuth lines (fig. 1-28).
	for k in [0.25, 0.5, 0.75]:
		var y: float = scope.end.y - scope.size.y * k
		d.line(Vector2(scope.position.x, y), Vector2(scope.end.x, y), col, d.THIN)
		var x: float = scope.position.x + scope.size.x * k
		d.line(Vector2(x, scope.position.y), Vector2(x, scope.end.y), col, d.THIN)
	# The range scale top right (VSD), the bars and PRF bottom left.
	var scale := "%d" % int(nm) if not vsr else "%d" % int(real.get("vsr_max", 1200))
	d.text(Vector2(scope.end.x - d.text_width(scale, SMALL) - 1, scope.position.y + 6), scale, SMALL, col)
	if not real.is_empty():
		var prf := String(ap.get("prf", "HI"))
		# HDR (TWS) and RAM (RWS on a bugged contact) from the auto acquisition switch forward, after the PRF.
		var mode_tag: String = "HDR" if mode == 5 and bool(ap.get("hdr", false)) else ""
		if mode == 4 and bool(ap.get("ram", false)):
			mode_tag = "RAM"
		d.text(
			Vector2(scope.position.x + 5, scope.end.y - 2),
			("%d %s %s" % [int(real.bars), prf, mode_tag]).strip_edges(),
			SMALL,
			col
		)
	# SNIFF listens (no radiating); FLOOD's beam ranges the nearest aircraft ahead for the gun (its range in NM).
	if bool(ap.get("sniff", false)):
		d.text(Vector2(0, 92), "SNIFF", SMALL + 1.0, col, 1, 132.0)
	elif bool(ap.get("flood", false)):
		var fm := float(ap.get("flood_m", -1.0))
		d.text(Vector2(0, 92), "FLOOD" + (" %.1f" % (fm / 1852.0) if fm >= 0.0 else ""), SMALL + 1.0, col, 1, 132.0)
	elif not bool(r.get("emit", false)):
		d.text(Vector2(0, 92), "NO RAD", SMALL + 1.0, col, 1, 132.0)
	# The antenna carets: azimuth on the bottom edge, elevation `<` on the left (VSD); the scan limits as ticks.
	var a: Vector2 = r.get("antenna", Vector2.ZERO)
	if mode != 2:
		var ax: float = scope.position.x + clampf(a.x, 0.0, 1.0) * scope.size.x
		d.poly(
			PackedVector2Array(
				[Vector2(ax - 2, scope.end.y + 3), Vector2(ax, scope.end.y), Vector2(ax + 2, scope.end.y + 3)]
			),
			col
		)
		var ay: float = scope.position.y + clampf(a.y, 0.0, 1.0) * scope.size.y
		d.poly(
			PackedVector2Array(
				[
					Vector2(scope.position.x - 1, ay - 2),
					Vector2(scope.position.x - 3, ay),
					Vector2(scope.position.x - 1, ay + 2)
				]
			),
			col
		)
	if not real.is_empty() and mode in [4, 5] and not real.get("exp", false):
		var vol: Vector4 = real.volume
		for edge in [vol.x, vol.y]:
			var x: float = place(Vector2(0.5 + edge / 120.0, 0)).x
			d.line(Vector2(x, scope.end.y), Vector2(x, scope.end.y - 3), col, d.LINE)
	_horizon(d, col)
	# The altitude coverage at the cursor (kft), top and bottom of the left edge (VSD).
	var cov: Vector2 = real.get("cursor_alt", Vector2(NAN, NAN))
	if not is_nan(cov.x) and not vsr and mode in [4, 5]:
		d.text(
			Vector2(scope.position.x + 1, scope.position.y + 6),
			"%d" % clampi(roundi(cov.x / 1000.0), -99, 99),
			SMALL,
			col
		)
		d.text(
			Vector2(scope.position.x + 1, scope.end.y - 9), "%d" % clampi(roundi(cov.y / 1000.0), -99, 99), SMALL, col
		)
	# The frame store (FS): the older search frames' hits, dimmer with age.
	for q: Vector3 in real.get("history", PackedVector3Array()) if mode == 4 and not vsr else []:
		var hp := place(Vector2(q.x, q.y))
		if scope.has_point(hp):
			d.fill(Rect2(hp - Vector2(2, 1), Vector2(4, 2)), Color(col, 0.6 / q.z))
	var h: float = d.heading_rad()
	var blank: bool = d.cockpit.ews.get("blank", false)  # an AIFF SCAN blanks the radar's own targets (ews.gd)
	var lock_p = null
	var sam: Array = real.get("sam", [])
	for ct in r.get("contacts", []) if not blank else []:
		var bug: bool = ct.locked or ct.get("selected", false)
		if mode == 2 and not ct.locked:
			continue
		if mode in [3, 6] and not bug:  # ACM and BORE: nothing until the lock
			continue
		if mode == 5 and float(ct.get("age", 0.0)) > 5.0 and Time.get_ticks_msec() % 500 < 250:
			continue
		if not ct.has("scope"):
			continue
		var p := place(ct.scope)
		if not scope.has_point(p):
			continue
		var hd := deg_to_rad(float(ct.get("heading", 0.0))) - h
		var fw := Vector2(sin(hd), -cos(hd))
		if bug:
			d.box(Rect2(p - Vector2(2.5, 2.5), Vector2(5, 5)), col, d.LINE)
			d.line(p + fw * 2.5, p + fw * 9.0, col, d.LINE)
			lock_p = p
		elif mode == 5 or sam.has(ct.key):
			d.fill(Rect2(p - Vector2(2, 2), Vector2(4, 4)), col)
			d.line(p + fw * 2.0, p + fw * 5.0, col, d.LINE)
		else:
			d.fill(Rect2(p - Vector2(2, 1), Vector2(4, 2)), col)  # a search hit
		d.shown.aa.tracks += 1
		if int(ct.get("raid", 0)) > 1:  # an unresolved raid: its aircraft count beside the return (RAM resolves it)
			d.text(p + Vector2(4, 0), "%d" % int(ct.raid), SMALL, col)
	# A jammer beyond its burn-through: a dashed strobe at its azimuth (docs/radar.md §8; the VSD's).
	if not blank:
		for az: float in r.get("strobes", PackedFloat64Array()):
			var x := place(Vector2(0.5 + az / (TAU / 3.0), 0)).x
			if x > scope.position.x and x < scope.end.x:
				d.dashed_line(Vector2(x, scope.end.y), Vector2(x, scope.position.y), col, d.THIN)
	# BCN: the tanker's beacon replies, two short bars (inferred) at its range and bearing.
	for b: Vector3 in r.get("beacons", []):
		var bp := world_place(b, Vector3(d.own_world().x, d.own_world().y, b.z), h, nm)
		if scope.has_point(bp):
			d.line(bp + Vector2(-3, -1.5), bp + Vector2(3, -1.5), col, d.LINE)
			d.line(bp + Vector2(-3, 1.5), bp + Vector2(3, 1.5), col, d.LINE)
			d.shown.aa.beacons += 1
	var own: Vector3 = d.cockpit.ews.get("own", Vector3.ZERO)
	if not vsr:
		_steerpoint(d, col, nm, h)
		# The AIFF's replies (the F-15's IFF symbols on the VSD: a circle a friend, a diamond an unknown).
		for rp in d.cockpit.ews.get("aiff", []):
			var p := world_place(rp.pos, own, h, nm)
			if not scope.has_point(p):
				continue
			d.shown.aa.replies += 1
			if rp.friend:
				d.circle(p, 3.5, col, d.LINE)
			else:
				d.poly(
					PackedVector2Array([p + Vector2(0, -4), p + Vector2(4, 0), p + Vector2(0, 4), p + Vector2(-4, 0)]),
					col,
					d.LINE,
					true
				)
	# The acquisition cursor: two short vertical bars.
	if not real.is_empty() and mode in [4, 5]:
		var q := place(real.cursor)
		for dx in [-1.6, 1.6]:
			d.line(q + Vector2(dx, -3.5), q + Vector2(dx, 3.5), col, d.LINE)
	# The lock's windows (VSD): its speed, aspect and heading on top, its altitude on the left, the closure beside a
	# caret at its range on the right.
	var lk: Dictionary = r.get("lock", {})
	if lock_p != null and not lk.is_empty():
		var asp: String = Mfd.aspect_text(float(lk.get("aspect", 0.0))).strip_edges()
		var trk := posmod(int(round(d.cockpit.true_deg(float(lk.get("heading", 0.0))))), 360)
		var top := "%d %s %03d" % [int(float(lk.get("speed", 0.0))), asp, trk]
		d.text(Vector2(0, scope.position.y + 6), top, SMALL, col, 1, 132.0)
		# NCTR (fig. 1-17: enabled on the wall, activated by the COOLIE switch inboard): the lock's type under its
		# window once the compressor modulation has been read, NCTR flashing while it is read (the layout inferred).
		var nctr := String(ap.get("nctr_id", ""))
		if bool(ap.get("nctr", false)):
			if nctr != "":
				d.text(Vector2(0, scope.position.y + 13), nctr, SMALL, col, 1, 132.0)
			elif Time.get_ticks_msec() % 500 < 350:
				d.text(Vector2(0, scope.position.y + 13), "NCTR", SMALL, col, 1, 132.0)
		d.shown.aa["nctr"] = nctr
		var alt := int(float(lk.get("pos", Vector3.ZERO).z) * 3.28084 / 100.0)
		d.text(
			Vector2(scope.position.x + 2, scope.get_center().y + 10), "%d-%d" % [alt / 10, absi(alt % 10)], SMALL, col
		)
		var y := clampf(lock_p.y, scope.position.y + 4, scope.end.y)
		var vc := "%d>" % int(float(r.get("closure", 0.0)) * 1.9438445)
		d.text(Vector2(scope.end.x - d.text_width(vc, SMALL), y + 2), vc, SMALL, col)


## The mode's name: PB6's legend.
func _mode(d, legend: String) -> void:
	d.legend_pb(6, legend)


## The APG-70's legends where fig. 1-28 puts them, a selected one boxed; returns them for the tests.
func _apg70_legends(d, ap: Dictionary, real: Dictionary, vsr: bool, mode: int) -> Array:
	var out := []
	var top := ["CHAN " + String(ap.chan), "", "E-1", "E-2", "E-3"]  # PB20 to PB16
	for k in 5:
		if top[k] != "":
			d.legend_pb(20 - k, top[k], k >= 2 and int(ap.ep) == k - 1)
			out.append(top[k])
	if mode == 4:
		d.legend_pb(7, "RGH", bool(ap.rgh))
		d.legend_pb(8, "VS", vsr)
		d.legend_pb(9, "BCN", bool(ap.bcn))
		out += ["RGH", "VS", "BCN"]
	# The right side's legends run down the edge, a letter a row (the figure's); RCD's time while recording.
	d.vertical(RIGHT, 25.0, "SNIFF", bool(ap.sniff))
	d.vertical(RIGHT, 61.0, "FLOOD", bool(ap.flood))
	var rec: bool = d.rcd_on()
	var tod := int(float(d.cockpit.state.get("tod", 0.0)))
	if rec:  # the central computer's clock time beside the record button (TO "Video tape recorder set")
		var c: Vector2 = d.pb_centre(12)
		for i in 2:
			var t := "%02d" % ([(tod / 3600) % 24, (tod / 60) % 60][i])
			d.text(Vector2(RIGHT - d.text_width(t, SMALL), c.y - 1 + 6 * i), t, SMALL, d.ink())
	else:
		d.vertical(RIGHT, 88.0, "RCD", false)
	out += ["SNIFF", "FLOOD", "%02d" % ((tod / 3600) % 24) if rec else "RCD"]
	# The left side: EL and FS over their values, GMTR down the edge with its setting beside it, VI.
	_stack(d, 2, "EL", "%d" % int(real.bars))
	var fs: PackedInt64Array = real.get("cntl", PackedInt64Array())
	_stack(d, 3, "FS", "%d" % (fs[6] + 1 if fs.size() > 6 else 1))
	d.vertical(3.0, 86.0, "GMTR", false, true)
	d.vertical(8.5, 86.0, String(ap.gmtr), false, true)
	d.vertical(3.0, 107.0, "VI", bool(ap.vi), true)
	out += ["EL", "FS", "GMTR", String(ap.gmtr), "VI"]
	return out


## Two lines beside a side push button (the figure's EL over its value).
func _stack(d, pb: int, a: String, b: String) -> void:
	var c: Vector2 = d.pb_centre(pb)
	d.text(Vector2(3, c.y - 1), a, SMALL, d.ink())
	d.text(Vector2(3, c.y + 5), b, SMALL, d.ink())


## The horizon line, broken in the middle with end ticks, rolled and moved 1 px per degree of pitch (the VSD's).
func _horizon(d, col: Color) -> void:
	var st: Dictionary = d.cockpit.state
	var rot := deg_to_rad(-float(st.get("roll", 0.0)))
	var o := Vector2(scope.get_center().x, scope.get_center().y + clampf(float(st.get("pitch", 0.0)), -40.0, 40.0))
	for sd in [-1.0, 1.0]:
		var pts := [Vector2(8 * sd, 0), Vector2(34 * sd, 0), Vector2(34 * sd, 3)]
		d.poly(PackedVector2Array(pts.map(func(q): return o + q.rotated(rot))), col, d.THIN)


## The steerpoint: a triangle at its range and bearing, its number under it (the VSD's destination).
func _steerpoint(d, col: Color, nm: float, h: float) -> void:
	var wps: Array = d.cockpit.nav_waypoints()
	var i: int = d.cockpit.current_waypoint
	if i < 0 or i >= wps.size():
		return
	var rel: Vector2 = wps[i].world - d.own_world()
	var az := wrapf(atan2(rel.x, rel.y) - h, -PI, PI)
	var p := place(Vector2(0.5 + az / (TAU / 3.0), rel.length() / (nm * 1851.8744)))
	if scope.has_point(p):
		d.poly(PackedVector2Array([p + Vector2(0, -3), p + Vector2(3, 2), p + Vector2(-3, 2)]), col, d.THIN, true)
		d.text(p + Vector2(-2, 8), "%d" % (i + 1), SMALL - 1.0, col)


## The push buttons (docs/f15i.md §4.3): PB6 the PRF (HI → MED → INTLV; in ACM its next pattern), PB7 RGH, PB8 VS in
## and out, PB9 BCN, PB2 the bars, PB3 the frame store, PB4 GMTR, PB5 VI, PB15 SNIFF, PB13 FLOOD, PB12 RCD (this
## display's recording), PB18 to PB16 E-1 to E-3, PB20 the channel. TWS is on TMS right (the auto acquisition switch's
## normal TWS, TO fig. 1-13), the azimuth on its key.
func press(d, pb: int) -> void:
	var r: Dictionary = d.cockpit.radar
	var mode := int(r.get("mode", 0))
	var real: Dictionary = r.get("real", {})
	if real.is_empty():
		return
	if mode == 6 and pb == 6:
		d.m._radar_event(Radar.EV_SUBMODE)
		return
	if pb == 15 and mode in [2, 3, 4, 5, 6] and not real.get("apg70", {}).is_empty():
		d.m._radar_event(Radar.EV_OVRD)  # SNIFF in and out in every A/A mode
		return
	if not mode in [4, 5] or real.get("apg70", {}).is_empty():
		return
	var ev = PRESS.get(pb)
	if ev != null and (mode == 4 or not pb in [7, 9]):
		d.m._radar_event(Radar.EV_APG70, ev)
		return
	match pb:
		8:
			if mode == 4:  # RWS → TWS → VS, VS → RWS
				for i in 1 if real.vsr else 2:
					d.m._radar_event(Radar.EV_SUBMODE)
		2:
			d.m._radar_event(Radar.EV_BARS)
		3:
			d.m._radar_event(Radar.EV_CNTL, 18)  # the frame store is the shared FCR's TGT HIS
		12:
			d.rcd_press()
