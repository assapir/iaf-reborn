extends Control
## Ours, the F-15I's up-front controls on its 3D cockpit's UFC_LCD glass (docs/f15i.md §4.5): the six rows of
## IafUfc.f15_lines in the glass's six windows, and the places of its option buttons, keypad keys and channel knobs for
## the clicks (cockpit3d.gd _attach_ufc). Places are the panel drawing's page px (tools/f15i/panel/panel_data.json
## `screens` UFC, `buttons` of item 5, `knobs`; tools/f15i/panel/tex.py's keypad grid KX / KY).

## The glass on the page: x0, y0, x1, y1.
const GLASS := Rect2(491, 514, 148, 148)
## Each window's centre row in the glass's picture (page y as GLASS maps it): the windows between the bezel's bars
## (panel 532, 557, 582.4, 606.5, 634.8), placed as the 3D glass shows them (the close-up shot, `_f15i_cockpit_shot.gd`
## ufc: the glass picture's top part sits under the bezel, so the rows fall below its page rectangle's even spacing).
const ROW_Y := [535.5, 558.8, 582.1, 604.0, 626.4, 650.7]
## The text's margin in the glass (page px) and its colour: the LCD's lit segments on its dark maroon floor (inferred:
## no photo shows the Ra'am's LCD lit).
const MARGIN := 4.0
const INK := Color(1.0, 0.78, 0.55)
## The option buttons PB1–PB5 down the left, PB6–PB10 up the right (TO fig. 1-20), page px centres.
const PB := {
	31: Vector2(471, 515.5),
	32: Vector2(471, 541),
	33: Vector2(471, 567),
	34: Vector2(471, 592),
	35: Vector2(471, 617),
	36: Vector2(655, 617),
	37: Vector2(655, 592),
	38: Vector2(655, 567),
	39: Vector2(655, 541),
	40: Vector2(655, 515.5),
}
## The keypad's columns and rows (page px edges) and each key's command 250 number (F15Key::from_id), fig. 1-18:
## GREC C/M, 1, 2, 3, GREC C/M; MARK, 4, 5, 6, I/P; the point, 7, 8, 9, SHF; A/P, CLR, 0, DATA, MENU.
const KX := [501, 526, 551, 576, 601, 627]
const KY := [661, 685, 710, 735, 758]
const KEYS := [[46, 1, 2, 3, 47], [50, 4, 5, 6, 44], [41, 7, 8, 9, 42], [43, 11, 0, 18, 12]]
## EMIS LMT right of the keypad; the UHF channel knobs by the scratchpad row, the VOL knobs below them (R1 inside R3
## on the left, R2 inside R4 on the right) and BRT under the left one (TO 1F-15E-1 fig. 1-18, the panel's `knobs`). A
## click on a knob's upper half turns it up, on its lower half down; on a VOL knob's left / right side its outer ring.
const EMIS := Vector2(679.5, 717.5)
const KNOBS := [Vector2(459.5, 644), Vector2(669.5, 641)]
const VOLS := [Vector2(476.8, 692.5), Vector2(647, 692.5)]
const BRT := Vector2(478, 742)

var cockpit
var _font: Font
var shown := PackedStringArray()
## The BRT knob's level the rows are drawn at (IafUfc.comms_state brt).
var brt := 1.0


func _ready() -> void:
	_font = Settings.display_font("mono")


func _process(_delta: float) -> void:
	var l: PackedStringArray = cockpit.ufc15_lines() if cockpit != null else PackedStringArray()
	var b: float = float(cockpit.ufc.comms_state().brt) if not l.is_empty() else brt
	if l != shown or b != brt:
		shown = l
		brt = b
		queue_redraw()
		var vp := get_parent() as SubViewport
		if vp != null:  # its viewport redraws only on a change of rows
			vp.render_target_update_mode = SubViewport.UPDATE_ONCE


func _draw() -> void:
	var k := size.x / GLASS.size.x  # px a page px
	var cell := (GLASS.size.x - 2.0 * MARGIN) / 20.0 * k
	var fs := int(minf(8.5 * k, cell / 0.62))
	for i in shown.size():
		var line := shown[i]
		var y := (float(ROW_Y[i]) - GLASS.position.y) * k
		for j in line.length():
			if line[j] != " ":
				var at := Vector2(MARGIN * k + (j + 0.5) * cell, y)
				draw_char(
					_font,
					at + Vector2(-_font.get_char_size(line.unicode_at(j), fs).x / 2.0, fs * 0.35),
					line[j],
					fs,
					Color(INK, brt)
				)


## The clickable places in `unit` px a glass width (cockpit3d.gd's clicks measure in Mfd.SIZE): {key number: centre}.
static func points(unit: float) -> Dictionary:
	var to := func(p: Vector2) -> Vector2: return (p - GLASS.position) / GLASS.size.x * unit
	var d := {}
	for id in PB:
		d[id] = to.call(PB[id])
	for r in KEYS.size():
		for c in KEYS[r].size():
			d[KEYS[r][c]] = to.call(Vector2((KX[c] + KX[c + 1]) / 2.0, (KY[r] + KY[r + 1]) / 2.0))
	d[45] = to.call(EMIS)
	d[20] = to.call(KNOBS[0] - Vector2(0, 4))
	d[21] = to.call(KNOBS[0] + Vector2(0, 4))
	d[48] = to.call(KNOBS[1] - Vector2(0, 4))
	d[49] = to.call(KNOBS[1] + Vector2(0, 4))
	# The VOL knobs and BRT, F15Key::Vol's numbers: 51 / 52 R1 up / down, 53 / 54 R2, 55 / 56 R3, 57 / 58 R4, 59 / 60 BRT.
	for i in 2:
		d[51 + 2 * i] = to.call(VOLS[i] - Vector2(0, 4))
		d[52 + 2 * i] = to.call(VOLS[i] + Vector2(0, 4))
		d[55 + 2 * i] = to.call(VOLS[i] + Vector2(6, 0))
		d[56 + 2 * i] = to.call(VOLS[i] - Vector2(6, 0))
	d[59] = to.call(BRT - Vector2(0, 4))
	d[60] = to.call(BRT + Vector2(0, 4))
	return d
