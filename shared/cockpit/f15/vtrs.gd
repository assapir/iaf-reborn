# Ours (docs/f15i.md §4.2): the F-15I's VTRS format on the display frame (f15_mpd.gd), 132 x 132 MFD px: the video tape
# recorder set's display of TO 1F-15E-1 fig. 1-48. RECORD OPTIONS at the top, FRONT COCKPIT's displays down the left
# (PB1 HUD, PB2 LEFT MPD, PB3 MPCD, PB4 RIGHT MPD), AFT COCKPIT's down the right (PB15 LEFT MPCD, PB14 LEFT MPD, PB13
# RIGHT MPD, PB12 RIGHT MPCD), each picked one with its boxed priority number (two at most); VTRS OPTIONS along the
# bottom: OFF, STBY, RUN (the one selected boxed) and AUTO (boxed when on). STBY or RUN with no record option shows a
# cue in the middle (its wording inferred: the TO names no text). The logic is IafMpd's (iaf_avionics::f15_formats
# Vtrs): STBY records on the pickle, RUN at once, AUTO the HUD with the gun and a target within 10 NM or after an A/A
# missile launch (pp. 1-134 to 1-136).
extends RefCounted

const SIZE := 5.0
const MODES := {6: "OFF", 7: "STBY", 8: "RUN"}


func draw(d) -> void:
	var ink: Color = d.ink()
	var v: Dictionary = d.vtrs()
	# The titles over PB1's and PB15's legends, clear of the MPCD's bezel.
	var y: float = d.pb_centre(1).y - 8.0
	_centred(d, 66.0, y - 7.0, "RECORD OPTIONS", ink)
	d.text(Vector2(3.0, y), "FRONT COCKPIT", SIZE, ink)
	d.text(Vector2(129.0 - d.text_width("AFT COCKPIT", SIZE), y), "AFT COCKPIT", SIZE, ink)
	var picks: PackedInt64Array = v.picks
	for i in v.options.size():
		var pb := int(v.options[i][0])
		var t := String(v.options[i][1])
		d.legend_pb(pb, t)
		var k := picks.find(i)
		if k >= 0:
			_priority(d, pb, t, k + 1, ink)
	_centred(d, 50.0, 113.0, "VTRS OPTIONS", ink)
	for pb in MODES:
		d.legend_pb(pb, MODES[pb], int(v.mode) == pb - 6)
	d.legend_pb(10, "AUTO", bool(v.auto))
	if v.cue:
		_centred(d, 66.0, 66.0, "NO RECORD OPTION", ink)
	v.titles_y = y
	d.shown.vtrs = v


## The boxed priority number beside a picked option, on its inner side (fig. 1-48).
func _priority(d, pb: int, t: String, n: int, ink: Color) -> void:
	var c: Vector2 = d.pb_centre(pb)
	var y: float = c.y + SIZE * 0.35
	var tw: float = d.text_width(t, 6.0)
	var nw: float = d.text_width(str(n), SIZE)
	var x: float = 3.0 + tw + 3.0 if pb <= 5 else 129.0 - tw - 3.0 - nw - 2.0
	d.text(Vector2(x + 1.0, y), str(n), SIZE, ink)
	d.box(Rect2(x, y - SIZE * 0.9, nw + 2.0, SIZE * 1.2), ink, d.THIN)


func _centred(d, x: float, y: float, t: String, ink: Color) -> void:
	d.text(Vector2(x - d.text_width(t, SIZE) / 2.0, y), t, SIZE, ink)


func press(d, pb: int) -> void:
	d.cockpit.mpd.vtrs_press(pb)
