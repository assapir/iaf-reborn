# Ours (docs/f15i.md §6.1): the F-15I's OWS format on the display frame (f15_mpd.gd), 132 x 132 MFD px: the overload
# warning system's severity code display of TO 1F-15E-1 fig. 1-10. The header ACC OVL FUS WNG LTL RTL PYL CFT MIT; the
# first row the worst overload condition of the flight, the second the latest, then the stored conditions (each
# excursion from 85 % of the allowable g at its peak, the latest first): ACC the g × 10, OVL the percent overload, a
# severity code (0 to 5) under each component loaded. MIN / MAX the flight's lowest and highest g at the lower
# right; CLR down the right edge at PB15 clears the matrix with weight on wheels (p. 1-36); RCD at PB13 is the frame's.
# The matrix is IafMpd's (iaf_avionics::f15_formats OwsMatrix); which component a chart limits is inferred.
extends RefCounted

const SIZE := 5.0
const TOP := 26.0
const ROW := 6.5
## The columns (MFD px): ACC, OVL, then the seven components.
const ACC_X := 10.0
const OVL_X := 23.0
const PART_X := 37.0
const PART_DX := 12.5
## Stored rows shown under the worst and the latest (to the MIN / MAX lines).
const LIST_ROWS := 7


func draw(d) -> void:
	var ink: Color = d.ink()
	var o: Dictionary = d.cockpit.mpd.ows()
	var head := ["ACC", "OVL"] + Array(o.parts)
	for i in head.size():
		_cell(d, i, TOP, String(head[i]), ink)
	var y := TOP + ROW
	for r in o.worst + o.latest:
		_row(d, r, y, ink)
		y += ROW
	y += ROW
	for k in mini(o.list.size(), LIST_ROWS):
		_row(d, o.list[k], y, ink)
		y += ROW
	d.vertical(d.RIGHT, d.pb_centre(15).y, "CLR")
	for i in 2:
		var t: String = ["MIN = %.1f", "MAX = %.1f"][i] % [float(o.min_g), float(o.max_g)][i]
		d.text(Vector2(108.0 - d.text_width(t, SIZE), 111.0 + 6.5 * i), t, SIZE, ink)
	d.shown.ows = {"rows": o.worst.size() + o.latest.size() + o.list.size()}


## One condition: ACC, OVL, and each loaded component's code.
func _row(d, r: Array, y: float, ink: Color) -> void:
	_cell(d, 0, y, str(int(r[0])), ink)
	_cell(d, 1, y, str(int(r[1])), ink)
	var codes: PackedInt32Array = r[2]
	for i in codes.size():
		if codes[i] >= 0:
			_cell(d, i + 2, y, str(codes[i]), ink)


## Column `i`'s text, centred on the column.
func _cell(d, i: int, y: float, t: String, ink: Color) -> void:
	var x: float = [ACC_X, OVL_X][i] if i < 2 else PART_X + PART_DX * (i - 2)
	d.text(Vector2(x - d.text_width(t, SIZE) / 2.0, y), t, SIZE, ink)


func press(d, pb: int) -> void:
	if pb == 15:
		d.cockpit.mpd.ows_clear(d.on_ground())
