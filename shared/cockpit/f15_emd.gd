extends Control
## Ours, the F-15I's engine monitor display on its 3D cockpit's EMD glass (docs/f15i.md §4.1 "The engine monitor
## display"): the cockpit state's "emd" (IafFlight.instruments, iaf_avionics::emd: each engine's RPM, TEMP, FF and OIL
## text and its nozzle, left then right) laid out as TO 1F-15E-1 figure 1-3 draws it: the left engine's values left of
## the legends, the right's right of them, each nozzle a pointer on a quarter arc from 0 (right) to 100 (down). The
## glass glows and shows only with the display's power (an empty "emd": dark, cockpit3d.gd _attach_emd).

## The legends and lit segments pale on the dark glass, as the seat photo shows the display (docs/f15i.md P1).
const INK := Color(0.88, 0.92, 0.86)
## The rows' centres (fraction of the height): ENGINE, RPM, TEMP, FF; OIL at the foot.
const ROWS := [0.1, 0.22, 0.35, 0.48]
const OIL_Y := 0.9
## The values' inner edges (fraction of the width), either side of the legends' column.
const LEFT_X := 0.37
const RIGHT_X := 0.63
## Each nozzle arc's centre (fraction of the size) and radius (fraction of the width): its 0 below the FF value,
## its 100 above the OIL row.
const NOZ := [Vector2(0.1, 0.56), Vector2(0.62, 0.56)]
const NOZ_R := 0.2

var cockpit
## The glass's material: its glow on with the display's power.
var mat: StandardMaterial3D
## The glow's colour (<model>.json `blank` EMD).
var glow := Color.BLACK
var shown := []
var _font: Font


func _ready() -> void:
	_font = Settings.display_font("mono")


func _process(_delta: float) -> void:
	var e: Array = cockpit.state.get("emd", []) if cockpit != null else []
	if mat != null:
		mat.emission_energy_multiplier = Settings.mfd_brightness if not e.is_empty() else 0.0
	if e != shown:
		shown = e
		queue_redraw()
		var vp := get_parent() as SubViewport
		if vp != null:  # its viewport redraws only on a change of readouts
			vp.render_target_update_mode = SubViewport.UPDATE_ONCE


func _text(s: String, at: Vector2, px: int, align: HorizontalAlignment) -> void:
	var w := size.x * 0.3
	var x := (
		at.x
		- (w if align == HORIZONTAL_ALIGNMENT_RIGHT else (w * 0.5 if align == HORIZONTAL_ALIGNMENT_CENTER else 0.0))
	)
	draw_string(_font, Vector2(x, at.y + px * 0.35), s, align, w, px, INK)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), glow)
	if shown.size() < 2:
		return
	var big := int(size.y * 0.12)
	var small := int(size.y * 0.055)
	var w := size.x
	var h := size.y
	_text("L", Vector2(w * 0.2, h * ROWS[0]), small, HORIZONTAL_ALIGNMENT_CENTER)
	_text("ENGINE", Vector2(w * 0.5, h * ROWS[0]), small, HORIZONTAL_ALIGNMENT_CENTER)
	_text("R", Vector2(w * 0.8, h * ROWS[0]), small, HORIZONTAL_ALIGNMENT_CENTER)
	for row in [[1, "RPM %"], [2, "TEMP °C"]]:
		_text(row[1], Vector2(w * 0.5, h * ROWS[row[0]]), small, HORIZONTAL_ALIGNMENT_CENTER)
	_text("FF", Vector2(w * 0.5, h * (ROWS[3] - 0.03)), small, HORIZONTAL_ALIGNMENT_CENTER)
	_text("PPH", Vector2(w * 0.5, h * (ROWS[3] + 0.03)), small, HORIZONTAL_ALIGNMENT_CENTER)
	for i in 3:
		_text(["NOZ", "POS", "%"][i], Vector2(w * 0.5, h * (0.62 + 0.06 * i)), small, HORIZONTAL_ALIGNMENT_CENTER)
	_text("OIL PSI", Vector2(w * 0.5, h * OIL_Y), small, HORIZONTAL_ALIGNMENT_CENTER)
	for e in 2:
		var text: PackedStringArray = shown[e][0]
		var x := w * (LEFT_X if e == 0 else RIGHT_X)
		var align := HORIZONTAL_ALIGNMENT_RIGHT if e == 0 else HORIZONTAL_ALIGNMENT_LEFT
		for r in 3:
			_text(text[r], Vector2(x, h * ROWS[r + 1]), big, align)
		_text(text[3], Vector2(x, h * OIL_Y), big, align)
		_nozzle(Vector2(NOZ[e].x * w, NOZ[e].y * h), w * NOZ_R, float(shown[e][1]), small)


## A nozzle's scale (a tick each 10 %, 0 / 50 / 100 marked) and its pointer at `n` (0-1, below 0 blank: no pointer).
func _nozzle(c: Vector2, r: float, n: float, px: int) -> void:
	for i in 11:
		var d := Vector2.from_angle(PI * 0.5 * i / 10.0)
		draw_line(c + d * r * (0.82 if i % 5 == 0 else 0.88), c + d * r, INK, maxf(1.0, r * 0.02))
	for m in [[0, "0"], [5, "50"], [10, "100"]]:
		_text(m[1], c + Vector2.from_angle(PI * 0.5 * m[0] / 10.0) * r * 1.18, px, HORIZONTAL_ALIGNMENT_CENTER)
	if n >= 0.0:
		draw_line(c, c + Vector2.from_angle(PI * 0.5 * n) * r * 0.78, INK, maxf(2.0, r * 0.07))
