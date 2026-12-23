# Ours (docs/f15i.md §4.4): the F-15I's ADI format, after TO 1F-15E-1 figs. 1-29 to 1-31 and 1-35: the attitude ball
# (the ground hatched, the pitch lines every 10° labelled 1-0, 2-0 …), the heading scale across the top with the
# command heading caret, the calibrated airspeed box (C) and the angle of attack (α) top left, the barometric altitude
# box (B) and the vertical velocity (VV) top right, the flight path symbol, the turn rate scale and the inclinometer
# along the foot, INS on PB4. Drawn in the frame's ink (f15_mpd.gd) in the display's 132 px.
extends RefCounted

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
	for p in range(-90, 91, 10):
		if p == 0:
			continue
		var m := hz - down * p * K
		clip.call(m - right * 4.0, m + right * 4.0, d.LINE)
		var lab := "%d-0" % (absi(p) / 10)
		var at := m + right * 6.0
		if Geometry2D.is_point_in_polygon(at, disc):
			d.text(at + Vector2(0, 2.0), lab, 4.5, ink)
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
	# Speed and angle of attack, altitude and vertical velocity (fig. 1-35: C [250] α 17.2, B [2200] VV -100). The speed
	# is the UFC's DATA 1 choice, C calibrated, T true or G ground speed; the radar altitude under VV while DATA 1 shows
	# it on the HUD (TO p. 1-62: "the HUD and EADI formats"; its place inferred).
	var u: Dictionary = d.cockpit.ufc_state
	var src := int(u.get("f15_speed", 0))
	var spd := float(st.get(["ias_kt", "tas_kt", "ground_kt"][src], st.get("speed_kt", 0.0)))
	_boxed(d, Vector2(10.0, 37.0), "CTG"[src], "%d" % int(round(spd)), ink)
	d.text(Vector2(10.0, 44.0), "α %.1f" % float(st.get("aoa", 0.0)), 4.5, ink)
	var alt := int(round(float(st.get("alt_ft", 0.0)) / 10.0) * 10)
	_boxed(d, Vector2(90.0, 37.0), "B", "%d" % alt, ink)
	d.text(Vector2(90.0, 44.0), "VV %d" % int(round(float(st.get("vs_fpm", 0.0)) / 10.0) * 10), 4.5, ink)
	if bool(u.get("f15_ralt", true)) and d.cockpit.up("rdr_alt") and st.get("agl_ft") != null:
		d.text(Vector2(100.0, 51.0), "R %d" % int(round(float(st.agl_ft) / 10.0) * 10), 4.5, ink)
	_ils(d, st, ink)
	_flight_path(d, st, ink)
	_turn_slip(d, st, ink)
	d.legend_pb(4, "AHRS" if d.cockpit.att_ahrs else "INS")  # the attitude and heading source (TO p. 1-112)


func press(d, pb: int) -> void:
	if pb == 4:
		d.cockpit.att_ahrs = not d.cockpit.att_ahrs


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
