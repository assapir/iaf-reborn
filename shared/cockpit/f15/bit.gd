# Ours (docs/f15i.md §4.2): the F-15I's BIT format on the display frame (f15_mpd.gd), 132 x 132 MFD px: the built-in
# test display of TO 1F-15E-1 fig. 1-12. BUILT-IN TEST at the top; the systems that can be tested around the edge (on
# the ground also DSPL, ADC / EXCS, INS and AFCS; AIU, RALT and LANT not in armed TF); AUTO (PB20), MAINT (PB18) and
# DETAIL (PB17) on the top row. A system's push button starts its initiated BIT, AUTO the AUTO BIT: the options give way
# to STOP (PB19); the upper window lists the systems in test, the lower one the systems failed (continuous monitoring
# and failed tests). DETAIL shows the functional status of the AFCS, the TGT FLIR, the NAV FLIR and the TF radar
# (p. 1-42), MAINT the systems failed this flight (inferred: the TO names the legend only). The logic is IafMpd's
# (iaf_avionics::f15_formats Bit).
extends RefCounted

const SIZE := 5.0
## The windows (fig. 1-12): the in-test window's and the failure window's top (MFD px).
const IN_TEST_Y := 34.0
const FAIL_Y := 66.0
## The windows' columns.
const COLS := [26.0, 60.0, 94.0]


func draw(d) -> void:
	var ink: Color = d.ink()
	var b: Dictionary = d.cockpit.mpd.bit(d.cockpit.damage_flags, d.on_ground(), _tf_armed(d))
	match int(b.page):
		1:
			_title(d, 22.0, "MAINT", ink)
			d.legend_pb(18, "MAINT", true)
			_list(d, Array(b.latched), FAIL_Y - 30.0, ink)
		2:
			_title(d, 22.0, "DETAIL", ink)
			d.legend_pb(17, "DETAIL", true)
			var y := 40.0
			for r in b.detail:
				d.text(Vector2(30.0, y), String(r[0]), SIZE, ink)
				d.text(Vector2(80.0, y), "GO" if r[1] else "NO-GO", SIZE, ink if r[1] else _warn(d))
				y += 8.0
		_:
			_main(d, b, ink)
	d.shown.bit = b


func _main(d, b: Dictionary, ink: Color) -> void:
	if b.testing:
		if b.auto:
			_title(d, 16.0, "AUTO", ink)
		_title(d, 22.0, "BUILT-IN TEST", ink)
		d.legend_pb(19, "STOP")
		d.legend_pb(17, "DETAIL")
	else:
		_title(d, 22.0, "BUILT-IN TEST", ink)
		d.legend_pb(20, "AUTO")
		d.legend_pb(18, "MAINT")
		d.legend_pb(17, "DETAIL")
		for o in b.options:
			_option(d, int(o[0]), String(o[1]).split(" "), ink)
	var tests := PackedStringArray()
	for n in b.in_test:
		tests.append("%s IN TEST" % n)
	var failures := Array(b.failures)
	# The CAS panel's AFCS BIT (the CAS BIT button; IafFlight.f15_systems bit): in test, failed or interrupted.
	match int(d.cockpit.cas_bit):
		1:
			tests.append("AFCS IN TEST")
		3:
			failures.append("AFCS")
		4:
			failures.append("AFCS INCOMP")
	_list(d, Array(tests), IN_TEST_Y, ink, 2)
	_list(d, failures, FAIL_Y, _warn(d))


## A push button's systems, a name a line: down the side beside the button, up from the bottom row's.
func _option(d, pb: int, names: PackedStringArray, ink: Color) -> void:
	var c: Vector2 = d.pb_centre(pb)
	var n := names.size()
	for i in n:
		var t: String = names[i]
		var w: float = d.text_width(t, SIZE)
		var at: Vector2
		if pb <= 5:
			at = Vector2(3.0, c.y + (i - (n - 1) / 2.0) * 5.5 + SIZE * 0.35)
		elif pb <= 10:
			at = Vector2(c.x - w / 2.0, 128.0 - (n - 1 - i) * 5.5)
		else:
			at = Vector2(129.0 - w, c.y + (i - (n - 1) / 2.0) * 5.5 + SIZE * 0.35)
		d.text(at, t, SIZE, ink)


## Names in columns from `y` down (two columns for "X IN TEST", three for the failures).
func _list(d, names: Array, y: float, col: Color, cols := 3) -> void:
	for k in names.size():
		var x: float = (
			(COLS[k % cols] if cols == 3 else [40.0, 92.0][k % 2]) - d.text_width(String(names[k]), SIZE) / 2.0
		)
		d.text(Vector2(x, y + 6.5 * (k / cols)), String(names[k]), SIZE, col)


func _title(d, y: float, t: String, ink: Color) -> void:
	d.text(Vector2(66.0 - d.text_width(t, SIZE * 1.2) / 2.0, y), t, SIZE * 1.2, ink)


## The failures' colour: red on the MPCD, the MPD's green.
func _warn(d) -> Color:
	return d.RED if d.colour() else d.ink()


## Armed TF: the navigation pod's terrain following operating (tf.gd's state).
func _tf_armed(d) -> bool:
	return bool(d.cockpit.nav.get("operating", false))


func press(d, pb: int) -> void:
	d.cockpit.mpd.bit_press(pb, d.on_ground(), _tf_armed(d), bool(d.cockpit.radar.get("emit", false)))
