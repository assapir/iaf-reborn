# Ours (docs/f15i.md §4.2): the F-15I's ENG format on the display frame (f15_mpd.gd), 132 x 132 MFD px: the engine
# monitor format of TO 1F-15E-1 fig. 1-4 (-229 engines): ENGINE, L and R over RPM%, TEMP C (FTIT), FF/PPH, NOZ POS%
# and OIL PSI, each value in the -229's range (p. 1-8A); out of range the limit, boxed (yellow on the MPCD, brighter on
# an MPD); OFF with no signal. ATDP TEST on PB20 (boxed when selected; low-speed ground operation only), RCD on PB13
# (the frame's). The values and rules are IafMpd's (iaf_avionics::f15_formats eng_values / eng_cell).
extends RefCounted

const SIZE := 6.0
## The table's columns (MFD px; fig. 1-4: the names right of the middle's left, the engines' columns right of them).
const NAME_X := 24.0
const L_X := 76.0
const R_X := 104.0
const TOP := 40.0
const ROW := 8.0
## An MPD's out-of-range value: at a greater intensity (inferred: a paler green).
const BRIGHT := Color(0.75, 1.0, 0.75)


func draw(d) -> void:
	var st: Dictionary = d.cockpit.state
	var ink: Color = d.ink()
	var at: Dictionary = d.cockpit.mpd.atdp(d.on_ground(), float(st.get("ground_kt", 0.0)))
	_atdp(d, bool(at.on), ink)
	d.text(Vector2(NAME_X, TOP), "ENGINE", SIZE, ink)
	_cell(d, L_X, TOP, "L", false, ink)
	_cell(d, R_X, TOP, "R", false, ink)
	var rows: Array = ClassDB.class_call_static(
		"IafMpd",
		"eng",
		PackedFloat32Array(st.get("engines_better", PackedFloat32Array())),
		PackedFloat32Array(st.get("engine_temp_c", PackedFloat32Array())),
		PackedFloat32Array(st.get("nozzle_oil", PackedFloat32Array())),
		PackedFloat32Array(st.get("engine_ff_pph", PackedFloat32Array()))
	)
	var y := TOP + ROW
	for r in rows:
		d.text(Vector2(NAME_X, y), String(r.name), SIZE, ink)
		_cell(d, L_X, y, String(r.l), bool(r.lb), ink)
		_cell(d, R_X, y, String(r.r), bool(r.rb), ink)
		y += ROW
	d.shown.eng = rows


## ATDP TEST on PB20, two lines (fig. 1-4), boxed when selected.
func _atdp(d, on: bool, ink: Color) -> void:
	var c: Vector2 = d.pb_centre(20)
	var w: float = d.text_width("ATDP", SIZE)
	for i in 2:
		var t: String = ["ATDP", "TEST"][i]
		d.text(Vector2(c.x - d.text_width(t, SIZE) / 2.0, 9.0 + 6.5 * i), t, SIZE, ink)
	if on:
		d.box(Rect2(c.x - w / 2.0 - 1.5, 3.5, w + 3.0, 14.0), ink, d.THIN)


## A value centred on its column; boxed (and yellow on the MPCD, brighter on an MPD) out of range.
func _cell(d, x: float, y: float, t: String, boxed: bool, ink: Color) -> void:
	var w: float = d.text_width(t, SIZE)
	var col: Color = (d.YELLOW if d.colour() else BRIGHT) if boxed else ink
	d.text(Vector2(x - w / 2.0, y), t, SIZE, col)
	if boxed:
		d.box(Rect2(x - w / 2.0 - 1.0, y - SIZE * 0.85, w + 2.0, SIZE * 1.1), col, d.THIN)


func press(d, pb: int) -> void:
	if pb == 20:
		var st: Dictionary = d.cockpit.state
		d.cockpit.mpd.atdp_press(d.on_ground(), float(st.get("ground_kt", 0.0)))
