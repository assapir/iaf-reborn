# Ours (docs/f15i.md §4.3): the F-15I's A/A radar format, drawn by the display frame (f15_mpd.gd) in its 132 × 132 MFD
# px. The layout is TO 1F-15E-1 fig. 1-28's (take command formats): a B-scope with three range lines and three azimuth
# lines, the horizon line, the acquisition cursor, the closure caret on the right (`950>`), the bars and PRF at the
# bottom left (`HI`), the ground speed (`G-380`) and true airspeed (`T376`) over the bottom row, the mode (`RWS-H`)
# under PB6 and VS boxed under PB8, EL on the left. The symbols are the F-15's VSD's (docs/real-mfd.md "VSD"): search
# hits small filled rectangles, a TWS track a filled square with a short heading line, the designated target or the
# lock a hollow square with a long one, the steerpoint a triangle with its number, the altitude coverage on the left
# edge, the range scale top right, IFF replies a circle (a friend) or a diamond. The radar is the shared real FCR
# (radar.rs, the Ra'am's row F15I; docs/radar.md §9) under the F-15's names (IafRadar.f15_mode). Inferred: AZ on PB3
# (the figure's FS), the lock's windows as the VSD's; the figure's other legends (CHAN, E-1..E-3, SNIFF, FLOOD, RCD,
# RGH, BCN, ENTER, FS, GMTR, VI) are functions the sim lacks and are not drawn.
extends RefCounted

const Radar := preload("res://shared/weapons/radar.gd")
const Mfd := preload("res://shared/cockpit/mfd.gd")
## The scope (MFD px): inside the side legends, over the bottom row's two text lines.
const SCOPE := Rect2(18, 13, 96, 98)
const SMALL := 5.0


## A place on the real FCR's scope (0..1 across ±60°, up the range or VSR closure) in MFD px.
static func place(q: Vector2) -> Vector2:
	return Vector2(SCOPE.position.x + SCOPE.size.x * q.x, SCOPE.end.y - SCOPE.size.y * q.y)


## A world point's place (its bearing off the nose across ±60° and its slant range over `nm`).
static func world_place(pos: Vector3, own: Vector3, heading: float, nm: float) -> Vector2:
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
	# PB6 the mode (`RWS-H`: the high PRF, the figure's), PB8 VS boxed in velocity search, PB2 / PB3 the scan's bars and
	# azimuth (inferred), stacked as the figure's EL.
	var legend := name + "-H" if name == "RWS" else name
	d.legend_pb(6, legend)
	if mode in [4, 5] and not real.is_empty():
		if mode == 4:
			d.legend_pb(8, "VS", vsr)
		_stack(d, 2, "EL", "%d" % int(real.bars))
		var az: String = ClassDB.class_call_static("IafF16Mfd", "fcr_azimuth", deg_to_rad(2.0 * float(real.half)))
		_stack(d, 3, "AZ", az.trim_prefix("A"))
	# The ground speed and true airspeed over PB6 and PB10.
	var st: Dictionary = d.cockpit.state
	d.text(Vector2(20, 120), "G-%d" % roundi(float(st.get("ground_kt", 0.0))), SMALL, col)
	var tas := "T%d" % roundi(float(st.get("tas_kt", 0.0)))
	d.text(Vector2(112 - d.text_width(tas, SMALL), 120), tas, SMALL, col)
	d.shown["aa"] = {"mode": legend, "tracks": 0, "replies": 0}
	if mode <= 1 or mode >= 7:
		d.text(Vector2(0, 64), "STBY" if mode == 1 else ("A/G" if mode >= 7 else "OFF"), 7.0, col, 1, 132.0)
		return
	# The grid: three range lines and three azimuth lines (fig. 1-28).
	for k in [0.25, 0.5, 0.75]:
		var y: float = SCOPE.end.y - SCOPE.size.y * k
		d.line(Vector2(SCOPE.position.x, y), Vector2(SCOPE.end.x, y), col, d.THIN)
		var x: float = SCOPE.position.x + SCOPE.size.x * k
		d.line(Vector2(x, SCOPE.position.y), Vector2(x, SCOPE.end.y), col, d.THIN)
	# The range scale top right (VSD), the bars and PRF bottom left.
	var scale := "%d" % int(nm) if not vsr else "%d" % int(real.get("vsr_max", 1200))
	d.text(Vector2(SCOPE.end.x - d.text_width(scale, SMALL) - 1, SCOPE.position.y + 6), scale, SMALL, col)
	if not real.is_empty():
		d.text(Vector2(SCOPE.position.x + 5, SCOPE.end.y - 2), "%d HI" % int(real.bars), SMALL, col)
	if not bool(r.get("emit", false)):
		d.text(Vector2(0, 92), "NO RAD", SMALL + 1.0, col, 1, 132.0)
	# The antenna carets: azimuth on the bottom edge, elevation `<` on the left (VSD); the scan limits as ticks.
	var a: Vector2 = r.get("antenna", Vector2.ZERO)
	if mode != 2:
		var ax: float = SCOPE.position.x + clampf(a.x, 0.0, 1.0) * SCOPE.size.x
		d.poly(
			PackedVector2Array(
				[Vector2(ax - 2, SCOPE.end.y + 3), Vector2(ax, SCOPE.end.y), Vector2(ax + 2, SCOPE.end.y + 3)]
			),
			col
		)
		var ay: float = SCOPE.position.y + clampf(a.y, 0.0, 1.0) * SCOPE.size.y
		d.poly(
			PackedVector2Array(
				[
					Vector2(SCOPE.position.x - 1, ay - 2),
					Vector2(SCOPE.position.x - 3, ay),
					Vector2(SCOPE.position.x - 1, ay + 2)
				]
			),
			col
		)
	if not real.is_empty() and mode in [4, 5] and not real.get("exp", false):
		var vol: Vector4 = real.volume
		for edge in [vol.x, vol.y]:
			var x: float = place(Vector2(0.5 + edge / 120.0, 0)).x
			d.line(Vector2(x, SCOPE.end.y), Vector2(x, SCOPE.end.y - 3), col, d.LINE)
	_horizon(d, col)
	# The altitude coverage at the cursor (kft), top and bottom of the left edge (VSD).
	var cov: Vector2 = real.get("cursor_alt", Vector2(NAN, NAN))
	if not is_nan(cov.x) and not vsr and mode in [4, 5]:
		d.text(
			Vector2(SCOPE.position.x + 1, SCOPE.position.y + 6),
			"%d" % clampi(roundi(cov.x / 1000.0), -99, 99),
			SMALL,
			col
		)
		d.text(
			Vector2(SCOPE.position.x + 1, SCOPE.end.y - 9), "%d" % clampi(roundi(cov.y / 1000.0), -99, 99), SMALL, col
		)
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
		if not SCOPE.has_point(p):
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
	# A jammer beyond its burn-through: a dashed strobe at its azimuth (docs/radar.md §8; the VSD's).
	if not blank:
		for az: float in r.get("strobes", PackedFloat64Array()):
			var x := place(Vector2(0.5 + az / (TAU / 3.0), 0)).x
			if x > SCOPE.position.x and x < SCOPE.end.x:
				d.dashed_line(Vector2(x, SCOPE.end.y), Vector2(x, SCOPE.position.y), col, d.THIN)
	var own: Vector3 = d.cockpit.ews.get("own", Vector3.ZERO)
	if not vsr:
		_steerpoint(d, col, nm, h)
		# The AIFF's replies (the F-15's IFF symbols on the VSD: a circle a friend, a diamond an unknown).
		for rp in d.cockpit.ews.get("aiff", []):
			var p := world_place(rp.pos, own, h, nm)
			if not SCOPE.has_point(p):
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
		d.text(Vector2(0, SCOPE.position.y + 6), top, SMALL, col, 1, 132.0)
		var alt := int(float(lk.get("pos", Vector3.ZERO).z) * 3.28084 / 100.0)
		d.text(
			Vector2(SCOPE.position.x + 2, SCOPE.get_center().y + 10), "%d-%d" % [alt / 10, absi(alt % 10)], SMALL, col
		)
		var y := clampf(lock_p.y, SCOPE.position.y + 4, SCOPE.end.y)
		var vc := "%d>" % int(float(r.get("closure", 0.0)) * 1.9438445)
		d.text(Vector2(SCOPE.end.x - d.text_width(vc, SMALL), y + 2), vc, SMALL, col)


## Two lines beside a side push button (the figure's EL over its value).
func _stack(d, pb: int, a: String, b: String) -> void:
	var c: Vector2 = d.pb_centre(pb)
	d.text(Vector2(3, c.y - 1), a, SMALL, d.ink())
	d.text(Vector2(3, c.y + 5), b, SMALL, d.ink())


## The horizon line, broken in the middle with end ticks, rolled and moved 1 px per degree of pitch (the VSD's).
func _horizon(d, col: Color) -> void:
	var st: Dictionary = d.cockpit.state
	var rot := deg_to_rad(-float(st.get("roll", 0.0)))
	var o := Vector2(SCOPE.get_center().x, SCOPE.get_center().y + clampf(float(st.get("pitch", 0.0)), -40.0, 40.0))
	for sd in [-1.0, 1.0]:
		var pts := [Vector2(8 * sd, 0), Vector2(34 * sd, 0), Vector2(34 * sd, 3)]
		d.poly(PackedVector2Array(pts.map(func(q): return o + q.rotated(rot))), col, d.THIN)


## The steerpoint: a triangle at its range and bearing, its number under it (the VSD's destination).
func _steerpoint(d, col: Color, nm: float, h: float) -> void:
	var wps: Array = d.cockpit.waypoints
	var i: int = d.cockpit.current_waypoint
	if i < 0 or i >= wps.size():
		return
	var rel: Vector2 = wps[i].world - d.own_world()
	var az := wrapf(atan2(rel.x, rel.y) - h, -PI, PI)
	var p := place(Vector2(0.5 + az / (TAU / 3.0), rel.length() / (nm * 1851.8744)))
	if SCOPE.has_point(p):
		d.poly(PackedVector2Array([p + Vector2(0, -3), p + Vector2(3, 2), p + Vector2(-3, 2)]), col, d.THIN, true)
		d.text(p + Vector2(-2, 8), "%d" % (i + 1), SMALL - 1.0, col)


## PB6 the next mode (RWS → TWS → VS in search; ACM's patterns: radar.rs cycle_submode), PB8 VS in and out, PB2 / PB3
## the bars and the azimuth.
func press(d, pb: int) -> void:
	var r: Dictionary = d.cockpit.radar
	var mode := int(r.get("mode", 0))
	var real: Dictionary = r.get("real", {})
	if real.is_empty():
		return
	match pb:
		6:
			d.m._radar_event(Radar.EV_SUBMODE)
		8:
			if mode == 4:  # RWS → TWS → VS, VS → RWS
				for i in 1 if real.vsr else 2:
					d.m._radar_event(Radar.EV_SUBMODE)
		2:
			if mode in [4, 5]:
				d.m._radar_event(Radar.EV_BARS)
		3:
			if mode in [4, 5]:
				d.m._radar_event(Radar.EV_AZIMUTH)
