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
## The MPD / MPCD cautions (fig. 1-11): three columns' centres as the figure draws them over the bottom row's legends
## (the first over TCN, the second between ILST and GT, the third over ILSN) and the text size, MFD px (the size
## inferred: the figure is line art; it keeps an 11-letter legend inside its column).
const CAUTION_X := [25.0, 55.5, 86.0]
const CAUTION_SIZE := 5.0

## The formats with the non-programmed record cue (TO 1F-15E-1 p. 1-133), its push button: PB13 (figs. 1-4 and 1-10),
## the HSI's PB12 (its PB13 steps the course); the A/A radar draws its own at PB12.
const RCD_PB := {
	"TGT_IR": 13,
	"AG_RDR": 13,
	"WPN1": 13,
	"WPN2": 13,
	"ADI": 13,
	"HSI": 12,
	"OWS": 13,
	"TF": 13,
	"ENG": 13,
	"TSD": 13,
	"HUD": 13,
	"TEWS": 13
}
## No recording cue on these formats (p. 1-136: PACS, BIT, DTM; p. 1-133: VTRS and the menus).
const NO_CUE := ["ARMT", "BIT", "DTM", "VTRS"]
## The right edge's vertical legends end here (aa_rdr.gd RIGHT).
const RIGHT := 126.5
const SMALL := 5.0

static var _font: Font
static var _font_of: Script
## The format drawings by id (null: none built), loaded once.
static var _scripts := {}
## The push buttons' places in mfd.gd's numbering where the cockpit model has them (cockpit3d.gd _attach; the F-15C
## Baz's colour display); {}: ALONG and MPCD_SIDE.
var places := {}
## The page's height in MFD px for a 132 px width: the F-15C's radar scope is wider than high.
var page_h := 132.0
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


## The other way: the TO's PB as mfd.gd's button number.
static func osb_of(pb: int) -> int:
	return range(1, 21).filter(func(o: int) -> bool: return pb_of(o) == pb)[0]


## PB `pb`'s button centre (MFD px) on this display.
func pb_centre(pb: int) -> Vector2:
	if not places.is_empty():
		return places[osb_of(pb)]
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
		at = Vector2(c.x - w / 2.0, (MPCD_TOP if unit == 2 and places.is_empty() else 0.0) + 3.0 + SIZE * 0.8)
	text(at, t, SIZE, col)
	if boxed:
		box(Rect2(at.x - 1.0, at.y - SIZE * 0.85, w + 2.0, SIZE * 1.1), col, THIN)


## Draws the display at the MFD's screen scale `s` (mfd.gd _draw).
func draw_format(s: float) -> void:
	begin(Vector2.ONE * m.BEZEL * s, s)
	var d := st()
	if _emer_adi():
		_fmt("ADI").draw(self)
	elif int(d.menu) > 0:
		_menu(d)
	else:
		var id := String(d.shown)
		var f = _fmt(id)
		if f != null:
			f.draw(self)
		if bool(d.get("fixed", false)):  # a scope of its own: no push buttons, menus or commanded marks
			end()
			return
		if bool(d.get("backup", false)):  # no menus nor recording cues (TO 1F-15E-1 p. 3-28A)
			pass
		elif cockpit.f15e():
			legend_pb(11, "M")
			_record_cues(id)
		else:
			legend_pb(11, String(d.legends[10]))
		if d.commanded:
			# Take command: the vertical bars between the bottom row's options (fig. 1-28).
			for k in 4:
				var x: float = (ALONG[k] + ALONG[k + 1]) / 2.0
				line(Vector2(x, 122.0), Vector2(x, 131.0), MONO, LINE)
	_cautions(d)
	end()


## The MPD / MPCD cautions on this display (IafMpd state cautions: [column, row, legend], fig. 1-11): three columns,
## the last row just over the bottom row's legends.
func _cautions(d: Dictionary) -> void:
	var lines: Array = d.get("cautions", [])
	var rows := 0
	for c in lines:
		rows = maxi(rows, int(c[1]) + 1)
	for c in lines:
		var t := String(c[2])
		var y := 120.0 - (rows - 1 - int(c[1])) * CAUTION_SIZE * 1.25
		text(Vector2(CAUTION_X[int(c[0])] - text_width(t, CAUTION_SIZE) / 2.0, y), t, CAUTION_SIZE, MONO)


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


## The VTRS's state this frame (IafMpd vtrs).
func vtrs() -> Dictionary:
	return cockpit.mpd.vtrs()


## This display records (non-programmed: its RCD push button).
func rcd_on() -> bool:
	return bool(vtrs().rcd[unit])


## The RCD push button: this display's non-programmed recording on or off; the flight recorder keeps each start and
## stop.
func rcd_press() -> void:
	var was := rcd_on()
	cockpit.mpd.rcd_press(unit)
	if rcd_on() != was:
		blackbox(
			cockpit,
			{"event": "vtrs", "display": ["MPD L", "MPD R", "MPCD"][unit], "format": String(st().shown), "on": not was}
		)


## Weight on wheels: the jet below 10 ft above the ground (as the Sufa's FLCS BIT, f16_mfd.gd).
func on_ground() -> bool:
	return float(cockpit.state.get("agl_ft", 0.0)) < 10.0


## The central computer's clock (the time of day): [hours, minutes] as two digits each.
func clock() -> Array:
	var tod := int(float(cockpit.state.get("tod", 0.0)))
	return ["%02d" % ((tod / 3600) % 24), "%02d" % ((tod / 60) % 60)]


## A legend a letter a row down the edge, centred on `y` (the right edge's letters against `x`, the left's from it);
## `boxed` a box around it.
func vertical(x: float, y: float, t: String, boxed := false, left := false) -> void:
	var step := 5.5
	var y0 := y - (t.length() - 1) * step / 2.0 + SMALL * 0.35
	var w := 0.0
	for i in t.length():
		w = maxf(w, text_width(t[i], SMALL))
	for i in t.length():
		var lw: float = text_width(t[i], SMALL)
		var lx := x + (w - lw) / 2.0 if left else x - w + (w - lw) / 2.0
		text(Vector2(lx, y0 + i * step), t[i], SMALL, ink())
	if boxed:
		var bx := x - 1.0 if left else x - w - 1.0
		box(Rect2(bx, y0 - SMALL * 0.85, w + 2.0, (t.length() - 1) * step + SMALL * 1.1), ink(), THIN)


## The recording cues (TO p. 1-133, 1-136): RCD down the right edge by its push button, the clock time beside it while
## the display records non-programmed; programmed recording: the clock time on the right side with an asterisk above
## and below (at PB14's height: inferred).
func _record_cues(id: String) -> void:
	if id in NO_CUE:
		return
	var v := vtrs()
	var t := clock()
	if RCD_PB.has(id):
		var y: float = pb_centre(RCD_PB[id]).y
		if bool(v.rcd[unit]):
			for i in 2:
				text(Vector2(RIGHT - text_width(t[i], SMALL), y - 1.0 + 6.0 * i), t[i], SMALL, ink())
		else:
			vertical(RIGHT, y, "RCD")
	if bool(v.programmed[unit]):
		var y: float = pb_centre(14).y - 8.0
		for i in 4:
			var s: String = ["*", t[0], t[1], "*"][i]
			text(Vector2(RIGHT - text_width(s, SMALL), y + 5.5 * i), s, SMALL, ink())


## A flight recorder (the blackbox) event from the cockpit's host (terrain_view.gd blackbox_event), when it has one.
static func blackbox(c: Node, e: Dictionary) -> void:
	var host = c.get_parent()
	while host != null and not host.has_method("blackbox_event"):
		host = host.get_parent()
	if host != null:
		host.blackbox_event(e)


## The format's drawing on this display (null: not built).
func _fmt(id: String):
	if not _fmts.has(id):
		var path := "res://shared/cockpit/f15/%s.gd" % id.to_lower()
		if not _scripts.has(path):
			_scripts[path] = load(path) if ResourceLoader.exists(path) else null
		_fmts[id] = _scripts[path].new() if _scripts[path] != null else null
	return _fmts[id]


## The MPCD on the emergency generator alone: the ADI format only, whatever was selected, its buttons doing nothing
## (TO 1F-15E-1 p. 3-23: "the front MPCD which will display ADI format and cautions").
func _emer_adi() -> bool:
	return unit == 2 and bool(cockpit.state.get("emer_gen_only", false))


## A push button in mfd.gd's numbering: the frame's, else the format's own.
func press(osb: int) -> void:
	if _emer_adi():
		return
	var pb := pb_of(osb)
	var r := int(cockpit.mpd.press(unit, pb))
	if r == -1:
		_event_mark()
	if r <= 0:
		return
	var id := String(st().shown)
	if RCD_PB.get(id, -1) == pb and cockpit.f15e():
		rcd_press()
		return
	var f = _fmt(id)
	if f != null and f.has_method("press"):
		f.press(self, pb)


## EVENT (MENU 1 PB19): a mark in the flight recorder (the blackbox's `event` mark; inferred: the TO names the
## legend only, fig. 1-24).
func _event_mark() -> void:
	blackbox(cockpit, {"event": "event_mark", "display": ["MPD L", "MPD R", "MPCD"][clampi(unit, 0, 2)]})


## The picture under the format's symbols (mfd.gd _draw_pictures), MFD px.
func draw_under(ci_under: CanvasItem) -> void:
	var d := st()
	if int(d.menu) > 0 or _emer_adi():
		return
	var f = _fmt(String(d.shown))
	if f != null and f.has_method("under"):
		f.under(self, ci_under)
