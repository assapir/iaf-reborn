extends Control
## Ours, the F-15C Baz's up-front control display (UFCD) on its cockpit's UFC_LCD glass: the page IafUfc.ufcd gives
## (iaf_avionics::ufc::ufcd) laid out as the maker's picture of the lit unit (modern-iaf/docs/research/f15baz.md §11.4):
## white on black, the tabs under the five upper keys, the options beside the side keys, the title between them, the
## radios' boxes and the grey strip of flight data. The colour of a radio's box is its side's there: blue left, red
## right.

const W := 100.0  # the page's width; its height follows the glass
const WHITE := Color(0.95, 0.97, 1.0)
const BLUE := Color(0.25, 0.5, 1.0)
const RED := Color(1.0, 0.3, 0.22)
const AMBER := Color(1.0, 0.72, 0.2)
const GREY := Color(0.30, 0.32, 0.35)
const SIZE := 6.0
## The side options' rows as shares of the height (the model's side keys, f15c.json ufc_keys 31 to 35).
const ROWS := [0.115, 0.2, 0.29, 0.385, 0.48]
const RADIO_Y := 0.6
const STRIP_Y := 0.77

var cockpit
var shown := {}
var brt := 1.0
## The DSPLY switch off: the glass dark, the unit working.
var lit := true
var _font: Font
var _k := 1.0


func _ready() -> void:
	_font = Settings.display_font("mono")


func _process(_delta: float) -> void:
	var p: Dictionary = cockpit.ufcd_page() if cockpit != null and lit else {}
	var b: float = float(cockpit.ufc.comms_state().brt) if not p.is_empty() else brt
	if p == shown and b == brt:
		return
	shown = p
	brt = b
	queue_redraw()
	var vp := get_parent() as SubViewport
	if vp != null:  # its viewport redraws only on a change
		vp.render_target_update_mode = SubViewport.UPDATE_ONCE


func _draw() -> void:
	if shown.is_empty():
		return
	_k = size.x / W
	var h := size.y / _k
	for i in 5:
		_cell(shown.tabs[i], Vector2(10.0 + 20.0 * i, 6.5), 0, 19.0)
		_cell(shown.left[i], Vector2(2.0, h * ROWS[i] + 2.0), -1, 47.0, int(shown.cursor) == i)
		_cell(shown.right[i], Vector2(98.0, h * ROWS[i] + 2.0), 1, 47.0, int(shown.cursor) == 5 + i)
	_text(Vector2(50.0, h * 0.115 - 4.5), shown.title, 0, WHITE, 4.5, 40.0)
	for i in 2:
		var r := Rect2(1.5 + 49.5 * i, h * RADIO_Y, 47.5, 9.0)
		draw_rect(Rect2(r.position * _k, r.size * _k), Color([BLUE, RED][i], brt), false, 0.6 * _k)
		_text(Vector2(r.get_center().x, r.position.y + 6.6), shown.radios[i], 0, [BLUE, RED][i], 5.4, 45.0)
	if shown.scratch != "":
		_text(Vector2(50.0, h * (RADIO_Y + STRIP_Y) / 2.0 + 6.5), shown.scratch, 0, AMBER, 6.5, 90.0)
	var top := h * STRIP_Y
	draw_rect(Rect2(0.0, top * _k, size.x, size.y - top * _k), Color(GREY, brt))
	var step := (h - top) / 5.0
	for i in 4:
		var y := top + step * (i + 0.72)
		_text(Vector2(2.0, y), shown.jet[i], -1, WHITE, 5.0, 22.0)
		_text(Vector2(47.0, y), shown.point[i], 0, WHITE, 4.6, 42.0)
		_text(Vector2(98.0, y), shown.status[i], 1, WHITE, 4.6, 30.0)

	# the foot's marks over the lower keys: the time shown, the steerpoint back and on
	_cell(["↻", true], Vector2(4.0, h - 2.6), 0, 10.0)
	_text(Vector2(30.0, h - 2.6), "▼", 0, WHITE, 4.6, 10.0)
	_text(Vector2(50.0, h - 2.6), "▲", 0, WHITE, 4.6, 10.0)


## [text, boxed] at `at` (the baseline), `side` -1 from the left, 0 centred, 1 to the right, at most `room` wide; under
## the cursor an amber bar.
func _cell(c: Array, at: Vector2, side: int, room: float, cursor := false) -> void:
	var t := String(c[0])
	if t == "" and not cursor:
		return
	var r := _text(at, t if t != "" else "-", side, WHITE, SIZE if side != 0 else 4.6, room)
	if bool(c[1]):
		draw_rect(r.grow(0.9 * _k), Color(WHITE, brt), false, 0.5 * _k)
	if cursor:
		draw_rect(Rect2(r.position.x, r.end.y + 1.0 * _k, r.size.x, 0.9 * _k), Color(AMBER, brt))


## Draws a text, narrowed to `room`; returns its box (px).
func _text(at: Vector2, t: String, side: int, col: Color, fs: float, room: float) -> Rect2:
	var px := int(fs * _k)
	var w := _font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	if w > room * _k:
		px = int(px * room * _k / w)
		w = _font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var x := at.x * _k - w * (side + 1) / 2.0
	draw_string(_font, Vector2(x, at.y * _k), t, HORIZONTAL_ALIGNMENT_LEFT, -1, px, Color(col, brt))
	return Rect2(x, at.y * _k - px * 0.74, w, px * 0.76)
