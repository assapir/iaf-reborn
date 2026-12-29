# Ours (docs/f15i.md §4.4): the F-15I's ADI format, after TO 1F-15E-1 figs. 1-29 to 1-31 and 1-35: the attitude ball
# (the ground hatched, the pitch marks every 5°, each tenth degree's between its two digits: 1-0, 2-0 …), the heading
# scale across the top with the command heading caret, the calibrated airspeed box (C) and the angle of attack (α) top
# left, the barometric altitude box (B) and the vertical velocity (VV) top right, the flight path symbol, the turn
# rate scale and the inclinometer along the foot, INS on PB4. Drawn in the frame's ink (f15_mpd.gd) in the display's
# 132 px. The central computer failed (cockpit.gd cc_failed): the backup format (TO 1F-15E-1 p. 3-28A): no angle of
# attack, airspeed, barometric altitude, command heading or attitude source; the ground speed and the radar altitude;
# the HSI's steer modes, course and data blocks. The INS failed: OFF beside INS and an X on the ball until PB4 takes
# the AHRS (p. 3-27); in the backup format, whose attitude is the INS's (p. 1-82), the X and no ground speed
# (inferred).
extends RefCounted

const Hsi := preload("res://shared/cockpit/f15/hsi.gd")

const C := Vector2(66.0, 66.0)
const R := 36.0
## px per degree of pitch on the ball (±40° across it).
const K := R / 40.0


func draw(d) -> void:
	var st: Dictionary = d.cockpit.state
	var ink: Color = d.ink()
	var roll := deg_to_rad(float(st.get("roll", 0.0)))
	var pitch := float(st.get("pitch", 0.0))
	var right := Vector2(cos(roll), -sin(roll))
	var down := Vector2(sin(roll), cos(roll))
	var hz := C + down * pitch * K
	var disc := PackedVector2Array()
	for i in 48:
		disc.append(C + Vector2.from_angle(TAU * i / 48.0) * R)
	var big := R * 4.0
	var clip := func(a: Vector2, b: Vector2, w: float) -> void:
		for seg in Geometry2D.intersect_polyline_with_polygon(PackedVector2Array([a, b]), disc):
			d.poly(seg, ink, w)
	# The ground hatched (fig. 1-35), the horizon, the pitch lines.
	for k in range(1, 40):
		var y := hz + down * k * 2.0
		clip.call(y - right * big, y + right * big, d.THIN)
	clip.call(hz - right * big, hz + right * big, d.BOLD)
	for p in range(-90, 91, 5):
		if p == 0:
			continue
		var m := hz - down * p * K
		var half := 1.3 if p % 10 == 0 else 1.8
		clip.call(m - right * half, m + right * half, d.LINE)
		if p % 10 == 0 and m.distance_to(C) < R - 4.0:
			for side: Array in [[-3.4, str(absi(p) / 10)], [3.4, "0"]]:
				var w: float = d.text_width(side[1], 4.5)
				d.text(m + right * float(side[0]) + Vector2(-w / 2.0, 1.7), side[1], 4.5, ink)
	d.circle(C, R, ink, d.THIN)
	# The bank scale's ticks at 10, 20, 30, 45, 60° and the roll pointer.
	for a in [-60, -45, -30, -20, -10, 0, 10, 20, 30, 45, 60]:
		var u := Vector2.from_angle(deg_to_rad(90.0 + a))
		d.line(C + u * R, C + u * (R + (4.0 if a % 30 == 0 else 2.5)), ink, d.THIN)
	var pu := Vector2.from_angle(PI / 2.0 + roll)
	d.poly(
		PackedVector2Array(
			[C + pu * (R - 4.0), C + pu * R + pu.orthogonal() * 2.0, C + pu * R - pu.orthogonal() * 2.0]
		),
		ink,
		d.LINE,
		true
	)
	# The aircraft reference (W) at the centre.
	d.poly(
		PackedVector2Array(
			[
				C + Vector2(-9, -1),
				C + Vector2(-4, -1),
				C + Vector2(-2, 3),
				C + Vector2(0, -1),
				C + Vector2(2, 3),
				C + Vector2(4, -1),
				C + Vector2(9, -1)
			]
		),
		ink,
		d.BOLD
	)
	# The heading scale (±25°, numbers every 10°) and the command heading caret (the steerpoint's bearing).
	var h := float(st.get("heading", 0.0))  # PB4's source, as the HSI card's
	var hdg: float = d.cockpit.true_deg(d.cockpit.ahrs_hdg if d.cockpit.att_ahrs else h)
	for deg in range(int(hdg) - 25, int(hdg) + 26):
		if posmod(deg, 5) != 0:
			continue
		var x := 66.0 + (deg - hdg) * 1.6
		d.line(Vector2(x, 24.0), Vector2(x, 24.0 - (2.5 if posmod(deg, 10) == 0 else 1.2)), ink, d.THIN)
		if posmod(deg, 10) == 0:
			var lab := "%02d" % (posmod(deg, 360) / 10)
			d.text(Vector2(x - d.text_width(lab, 4.5) / 2.0, 20.0), lab, 4.5, ink)
	d.line(Vector2(26.0, 24.0), Vector2(106.0, 24.0), ink, d.THIN)
	d.poly(PackedVector2Array([Vector2(64.0, 28.0), Vector2(66.0, 25.0), Vector2(68.0, 28.0)]), ink, d.LINE)
	var c: Control = d.cockpit
	if c.cc_failed:
		_backup(d, st, ink)
		_ils(d, st, ink)
		_path_or_x(d, st, ink, c.ins_out)
		_turn_slip(d, st, ink)
		return
	# Speed and angle of attack, altitude and vertical velocity (fig. 1-35: C [250] α 17.2, B [2200] VV -100). The speed
	# is the UFC's DATA 1 choice, C calibrated, T true or G ground speed; the radar altitude under VV while DATA 1 shows
	# it on the HUD (TO p. 1-62: "the HUD and EADI formats"; its place inferred).
	var u: Dictionary = d.cockpit.ufc_state
	var src := int(u.get("f15_speed", 0))
	var spd := float(st.get(["ias_kt", "tas_kt", "ground_kt"][src], st.get("speed_kt", 0.0)))
	var air: bool = not c.adc_out  # the air data computer failed: its values OFF (p. 3-26)
	_boxed(d, Vector2(10.0, 37.0), "CTG"[src], "%d" % int(round(spd)) if air or src == 2 else "OFF", ink)
	d.text(Vector2(10.0, 44.0), "α %.1f" % float(st.get("aoa", 0.0)) if air else "α OFF", 4.5, ink)
	var alt := int(round(float(st.get("alt_ft", 0.0)) / 10.0) * 10)
	_boxed(d, Vector2(90.0, 37.0), "B", "%d" % alt if air else "OFF", ink)
	var vv := int(round(float(st.get("vs_fpm", 0.0)) / 10.0) * 10)
	d.text(Vector2(90.0, 44.0), "VV %d" % vv if air else "VV OFF", 4.5, ink)
	if bool(u.get("f15_ralt", true)) and d.cockpit.up("rdr_alt") and st.get("agl_ft") != null:
		d.text(Vector2(100.0, 51.0), "R %d" % int(round(float(st.agl_ft) / 10.0) * 10), 4.5, ink)
	_ils(d, st, ink)
	_path_or_x(d, st, ink, c.ins_out and not c.att_ahrs)
	_turn_slip(d, st, ink)
	# The attitude and heading source (TO p. 1-112).
	d.legend_pb(4, "AHRS" if c.att_ahrs else ("INS OFF" if c.ins_out else "INS"))


## The backup format's own items: the speed over the ground, the radar altitude, the steer modes along the foot with the
## course (the HSI's buttons), the TACAN's and the steerpoint's blocks (their places the HSI's: inferred).
func _backup(d, st: Dictionary, ink: Color) -> void:
	var c: Control = d.cockpit
	_boxed(d, Vector2(10.0, 37.0), "G", "OFF" if c.ins_out else "%d" % int(round(float(st.get("ground_kt", 0.0)))), ink)
	if not c.adc_out:
		d.text(Vector2(90.0, 44.0), "VV %d" % int(round(float(st.get("vs_fpm", 0.0)) / 10.0) * 10), 4.5, ink)
	if c.up("rdr_alt") and st.get("agl_ft") != null:
		_boxed(d, Vector2(90.0, 37.0), "R", "%d" % int(round(float(st.agl_ft) / 10.0) * 10), ink)
	for i in Hsi.MODES.size():
		d.legend_pb(6 + i, Hsi.MODES[i], i == int(c.hsi_mode))
	d.legend_pb(14, "CRS")
	d.text(Vector2(118.0, 74.0), "%03d" % posmod(roundi(c.hsi_crs), 360), 4.5, ink)
	d.legend_pb(15, "▲")
	d.legend_pb(13, "▼")
	var tcn: Dictionary = c.ufc.tacan(c.ufc_nav()) if c.ufc != null else {}
	if not tcn.is_empty() and not bool(tcn.get("aa", false)):  # TO p. 1-129
		Hsi.block(d, Vector2(4.0, 106.0), "TCN %s" % String(tcn.name).left(6), tcn.bearing, float(tcn.range_m), ink)
	var stp: Dictionary = c.steer_bearing()
	if not stp.is_empty():
		Hsi.block(d, Vector2(94.0, 106.0), "STR %d" % stp.number, stp.bearing, float(stp.range_m), ink)


func press(d, pb: int) -> void:
	var c: Control = d.cockpit
	if c.cc_failed:
		if pb in [13, 15]:
			c.hsi_crs = fposmod(c.hsi_crs + (1.0 if pb == 15 else -1.0), 360.0)
		elif pb >= 6 and pb <= 10:
			c.hsi_mode = pb - 6
	elif pb == 4:
		d.cockpit.att_ahrs = not d.cockpit.att_ahrs


## The flight path symbol while the INS works; an X over the ball (`x`) without a good attitude source (TO p. 3-27).
func _path_or_x(d, st: Dictionary, ink: Color, x: bool) -> void:
	if not d.cockpit.ins_out:
		_flight_path(d, st, ink)
	if x:
		var r := R * 0.7
		d.line(C - Vector2(r, r), C + Vector2(r, r), ink, d.BOLD)
		d.line(C + Vector2(-r, r), C + Vector2(r, -r), ink, d.BOLD)


## The flight path symbol (fig. 1-29): a circle with wings at the jet's flight path in the body's axes (the ball
## turns, the symbol does not): the angle of attack below the miniature aircraft, the velocity's angle off the nose
## sideways (drift and sideslip; terrain_view.gd's state "drift") beside it.
func _flight_path(d, st: Dictionary, ink: Color) -> void:
	var at := (
		C
		+ Vector2(clampf(float(st.get("drift", 0.0)), -20.0, 20.0), clampf(float(st.get("aoa", 0.0)), -20.0, 30.0)) * K
	)
	d.circle(at, 2.0, ink, d.LINE)
	d.line(at + Vector2(-6.0, 0.0), at + Vector2(-2.0, 0.0), ink, d.LINE)
	d.line(at + Vector2(2.0, 0.0), at + Vector2(6.0, 0.0), ink, d.LINE)
	d.line(at + Vector2(0.0, -2.0), at + Vector2(0.0, -4.5), ink, d.LINE)


## The turn rate scale and its pointer over the inclinometer at the foot (fig. 1-29): the pointer at the body's yaw
## rate, the scale's marks a standard-rate turn (3°/s) either side of the centre, the pointer stopping at two
## (inferred: the TO gives no scale); the slip ball under it, a tenth of a g sideways a ball's width (inferred).
func _turn_slip(d, st: Dictionary, ink: Color) -> void:
	var y := 106.0
	d.line(Vector2(50.0, y), Vector2(82.0, y), ink, d.THIN)
	for k in [-1, 0, 1]:
		d.line(Vector2(66.0 + k * 8.0, y), Vector2(66.0 + k * 8.0, y - (2.5 if k == 0 else 2.0)), ink, d.THIN)
	var tx := 66.0 + clampf(float(st.get("yaw_rate_dps", 0.0)) / 3.0, -2.0, 2.0) * 8.0
	d.poly(
		PackedVector2Array([Vector2(tx, y - 1.0), Vector2(tx - 2.0, y - 4.0), Vector2(tx + 2.0, y - 4.0)]),
		ink,
		d.LINE,
		true
	)
	d.box(Rect2(56.0, 108.0, 20.0, 5.0), ink, d.THIN)
	d.line(Vector2(63.5, 108.0), Vector2(63.5, 113.0), ink, d.THIN)
	d.line(Vector2(68.5, 108.0), Vector2(68.5, 113.0), ink, d.THIN)
	var bx := 66.0 - clampf(float(st.get("lateral_g", 0.0)) / 0.1, -1.6, 1.6) * 5.0
	d.circle(Vector2(bx, 110.5), 1.8, ink, d.LINE)


func _boxed(d, at: Vector2, tag: String, value: String, ink: Color) -> void:
	d.text(at, tag, 4.5, ink)
	var w: float = d.text_width(value, 5.0) + 3.0
	d.box(Rect2(at.x + 4.0, at.y - 5.0, w, 6.5), ink, d.THIN)
	d.text(at + Vector2(5.5, 0), value, 5.0, ink)


## The ILS cues with the gear handle down and an ILS reading (fig. 1-35 sheet 1, as the HUD's ILS): the localizer's
## deviation scale under the heading scale, the glideslope's left of the ball (two dots a side: 1.25° and 0.35° a dot,
## inferred: the TO gives no scale), their pointers, and the bank (localizer) and pitch (glideslope) steering bars.
func _ils(d, st: Dictionary, ink: Color) -> void:
	if not st.has("ils") or not d.cockpit.gear_handle_down:
		return
	var dev: Vector2 = st.ils
	var lx := clampf(dev.x / 1.25, -2.0, 2.0) * 8.0
	var gy := clampf(dev.y / 0.35, -2.0, 2.0) * 8.0
	for k in [-2, -1, 1, 2]:
		d.circle(Vector2(66.0 + k * 8.0, 31.0), 0.9, ink, d.THIN)
		d.circle(Vector2(24.0, 66.0 + k * 8.0), 0.9, ink, d.THIN)
	var lp := Vector2(66.0 + lx, 31.0)
	d.poly(PackedVector2Array([lp + Vector2(-2, 2.5), lp, lp + Vector2(2, 2.5)]), ink, d.LINE)
	var gp := Vector2(24.0, 66.0 + gy)
	d.poly(PackedVector2Array([gp + Vector2(-2.5, -2), gp, gp + Vector2(-2.5, 2)]), ink, d.LINE)
	d.line(Vector2(66.0 + lx, 66.0 - 22.0), Vector2(66.0 + lx, 66.0 + 22.0), ink, d.BOLD)
	d.line(Vector2(66.0 - 22.0, 66.0 + gy), Vector2(66.0 + 22.0, 66.0 + gy), ink, d.BOLD)
