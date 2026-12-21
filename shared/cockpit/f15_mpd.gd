# Ours (docs/f15i.md §4.2): the F-15I's front display frame, one per display (the left MPD, the right MPD, the MPCD;
# mfd.gd nodes 0, 1, 2), drawn into its 132 × 132 MFD px. What each display shows, the menus, PROG, the master-mode
# programming and take command are IafMpd's (crates/iaf-avionics/src/mpd.rs, TO 1F-15E-1 figs. 1-24 to 1-28); this
# file draws the frame (the menus' legends, M on PB11, the take command bars) and hands the format shown to its
# drawing, `shared/cockpit/f15/<id lower case>.gd`. A format without a drawing shows the lit blank display.
#
# A format's drawing (B, C, D, the formats' jobs, add their own files; none edits this one): `extends RefCounted`, made
# once per display with `new()`, and
#   func draw(d) -> void              the format in MFD px (d: this frame: its primitives, d.cockpit, d.unit, d.ink())
#   func press(d, pb: int) -> void    optional: the format's own push button (the TO's PB1–PB20; PB11 is the frame's M)
#   func under(d, ci: CanvasItem)     optional: a picture under the symbols (the TGT IR video), MFD px
# Legends go by push button: d.legend_pb(pb, text, boxed).
extends "res://shared/cockpit/pcd_formats.gd"

## The MPDs' monochrome green and the legends' (the MPCD's legends too; inferred: TO fig. 1-24 is line art).
const MONO := Color8(0, 255, 0)
const SIZE := 6.0
## The push buttons' centres in MFD px along each edge (the panel's drawing, tools/f15i/panel/panel_data.json: the
## buttons 20.5 px apart from 25, 9 px outside the glass; MPD_L, MPD_R and MPCD within 4 px of these).
const ALONG := [25.0, 45.0, 66.0, 86.0, 107.0]
const OUT := 9.0
## The MPCD's glass in the 3D cockpit sits higher in its bezel than the MPDs': its side buttons face these heights
## (MFD px) and its top 9 px lie under the bezel, so the top row's legends are drawn below that band (both measured on
## the close-up render, `_f15i_cockpit_shot.gd` SHOT_MPCD=menu).
const MPCD_SIDE := [33.0, 54.5, 76.0, 98.0, 120.0]
const MPCD_TOP := 9.0

static var _font: Font
static var _font_of: Script
## The format drawings by id (null: none built), loaded once.
static var _scripts := {}
## The menus' formats (IafMpd formats): their legends by id, read once.
static var _legends := {}

var m: Control
## The display: 0 the left MPD, 1 the right MPD, 2 the MPCD.
var unit := 0
## This display's format drawings, by id.
var _fmts := {}


func _init(mfd: Control) -> void:
	if _font_of != Settings.get_script():
		_font = Settings.display_font("mono")
		_font_of = Settings.get_script()
	super(mfd, mfd.cockpit, _font)
	m = mfd
	unit = mfd.index


## The frame's state (IafMpd state).
func st() -> Dictionary:
	return cockpit.mpd.state(unit)


## The ink of the frame and a monochrome format: the MPDs' green (MPD), the same on the MPCD's legends.
func ink() -> Color:
	return MONO


## The MPCD is the colour display.
func colour() -> bool:
	return unit == 2


## mfd.gd's button number (top 1-5 and bottom 6-10 left to right, left 11-15 and right 16-20 top to bottom) as the
## TO's PB (PB1-5 down the left, PB6-10 along the bottom, PB11-15 up the right, PB16-20 along the top right to left).
static func pb_of(osb: int) -> int:
	if osb <= 5:
		return 21 - osb
	if osb <= 10:
		return osb
	if osb <= 15:
		return osb - 10
	return 31 - osb


## PB `pb`'s button centre (MFD px) on this display.
func pb_centre(pb: int) -> Vector2:
	var side: Array = MPCD_SIDE if unit == 2 else ALONG
	if pb <= 5:
		return Vector2(-OUT, side[pb - 1])
	if pb <= 10:
		return Vector2(ALONG[pb - 6], 132.0 + OUT)
	if pb <= 15:
		return Vector2(132.0 + OUT, side[15 - pb])
	return Vector2(ALONG[20 - pb], -OUT)


## The buttons' centres in mfd.gd's numbering, for the 3D screen's clicks (cockpit3d.gd _attach).
func osb_points() -> Dictionary:
	var out := {}
	for osb in range(1, 21):
		out[osb] = pb_centre(pb_of(osb))
	return out


## A legend beside PB `pb` (inside the glass: centred under the top row's and over the bottom row's buttons, against
## the edge at the sides); `boxed` a box around it (PROG, the programmed formats).
func legend_pb(pb: int, t: String, boxed := false, col := MONO) -> void:
	if t == "":
		return
	var c := pb_centre(pb)
	var w := text_width(t, SIZE)
	var at: Vector2
	if pb <= 5:
		at = Vector2(3.0, c.y + SIZE * 0.35)
	elif pb <= 10:
		at = Vector2(c.x - w / 2.0, 128.0)
	elif pb <= 15:
		at = Vector2(129.0 - w, c.y + SIZE * 0.35)
	else:
		at = Vector2(c.x - w / 2.0, (MPCD_TOP if unit == 2 else 0.0) + 3.0 + SIZE * 0.8)
	text(at, t, SIZE, col)
	if boxed:
		box(Rect2(at.x - 1.0, at.y - SIZE * 0.85, w + 2.0, SIZE * 1.1), col, THIN)


## Draws the display at the MFD's screen scale `s` (mfd.gd _draw).
func draw_format(s: float) -> void:
	begin(Vector2.ONE * m.BEZEL * s, s)
	var d := st()
	if int(d.menu) > 0:
		_menu(d)
	else:
		var f = _fmt(String(d.shown))
		if f != null:
			f.draw(self)
		legend_pb(11, "M")
		if d.commanded:
			# Take command: the vertical bars between the bottom row's options (fig. 1-28).
			for k in 4:
				var x: float = (ALONG[k] + ALONG[k + 1]) / 2.0
				line(Vector2(x, 122.0), Vector2(x, 131.0), MONO, LINE)
	end()


## MENU 1 / 2: the legends (PROG and the programmed formats boxed while programming), the program in the middle: each
## format's name, its boxed sequence number and its master modes (fig. 1-25).
func _menu(d: Dictionary) -> void:
	for i in 20:
		legend_pb(i + 1, String(d.legends[i]), bool(d.boxed[i]))
	if _legends.is_empty():
		for f in ClassDB.class_call_static("IafMpd", "formats"):
			_legends[String(f.id)] = String(f.legend)
	var y := 56.0
	for k in d.program.size():
		var p: Array = d.program[k]
		var name: String = _legends.get(String(p[0]), String(p[0]))
		var n := str(k + 1)
		text(Vector2(62.0 - text_width(name, SIZE), y), name, SIZE, MONO)
		box(Rect2(63.5, y - SIZE * 0.85, text_width(n, SIZE) + 3.0, SIZE * 1.1), MONO, THIN)
		text(Vector2(65.0, y), n, SIZE, MONO)
		var mm := PackedStringArray()
		for b in [1, 2, 0]:  # A/A, A/G, NAV
			if int(p[1]) & (1 << b):
				mm.append(["NAV", "A/A", "A/G"][b])
		text(Vector2(71.0, y), " ".join(mm), SIZE, MONO)
		y += SIZE * 1.5


## The format's drawing on this display (null: not built).
func _fmt(id: String):
	if not _fmts.has(id):
		var path := "res://shared/cockpit/f15/%s.gd" % id.to_lower()
		if not _scripts.has(path):
			_scripts[path] = load(path) if ResourceLoader.exists(path) else null
		_fmts[id] = _scripts[path].new() if _scripts[path] != null else null
	return _fmts[id]


## A push button in mfd.gd's numbering: the frame's, else the format's own.
func press(osb: int) -> void:
	var pb := pb_of(osb)
	var r := int(cockpit.mpd.press(unit, pb))
	if r == -1:
		_event_mark()
	if r <= 0:
		return
	var f = _fmt(String(st().shown))
	if f != null and f.has_method("press"):
		f.press(self, pb)


## EVENT (MENU 1 PB19): a mark in the flight recorder (the blackbox's `event` mark; inferred: the TO names the
## legend only, fig. 1-24).
func _event_mark() -> void:
	var host = cockpit.get_parent()
	while host != null and not host.has_method("blackbox_event"):
		host = host.get_parent()
	if host != null:
		host.blackbox_event({"event": "event_mark", "display": ["MPD L", "MPD R", "MPCD"][clampi(unit, 0, 2)]})


## The picture under the format's symbols (mfd.gd _draw_pictures), MFD px.
func draw_under(ci_under: CanvasItem) -> void:
	var d := st()
	if int(d.menu) > 0:
		return
	var f = _fmt(String(d.shown))
	if f != null and f.has_method("under"):
		f.under(self, ci_under)
