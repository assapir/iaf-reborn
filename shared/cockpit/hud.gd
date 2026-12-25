# HUD symbology (docs/cockpit.md "HUD symbology"), drawn crisp at screen resolution in the original's
# 640x480 pixel layout (×ui scale). v1.1 FUN_00530b70 and its helpers: the field (clipped to the [HUD]
# borders) holds the pitch ladder / flight path marker (FUN_00538c90), the ILS (FUN_005309a0), the gun cross,
# waypoint marker and target box (FUN_0052f690) and the weapon symbols; the heading tape (FUN_00537cd0), the
# speed (FUN_005386c0) and altitude (FUN_005381c0) scales and the text block (FUN_0052ef20) sit on and
# beyond the field's edges and are drawn unclipped by a sibling layer (`outer`).
# The conformal ladder (projected through the camera) is our option (Extras > HUD pitch ladder); so is the Real
# HUD (Extras > HUD: an F-16 style symbology laid out by iaf_avionics::real_hud, drawn here).
extends Control

const Img := preload("res://shared/util/img.gd")
const Mfd := preload("res://shared/cockpit/mfd.gd")

## v1.1 ladder scale (original 640x480 pixels per degree) and rungs drawn: ±15° around the marker.
const LADDER_PX_PER_DEG := 12.0
const LADDER_RUNGS := 7
## The Real HUD's horizon is the projected level point while the pitch is within this (°); steeper, it is placed from
## the point this far from the nose (real_hud()).
const HORIZON_EXACT_DEG := 20.0
## GunRetPositionY of the five cockpits v1.1 lowered by 10 px (docs/v1.1.md "Data files"): with v1.0
## cockpit data the v1.1 value is used, so the cross sits on the v1.1 bullet line.
const GUN_RET_V10 := {"cfir": 170.0, "f15": 170.0, "f16": 150.0, "f4-2000": 155.0, "mirage": 130.0}
const GUN_RET_V11_SHIFT := -10.0
## m → NM (0x600e58) and m/s → kt (0x600e48).
const M_TO_NM := 0.00053937
const MS_TO_KT := 1.9427955

var cockpit: Control
## Camera the world is rendered with; aircraft attitude comes from `cockpit.state`.
var camera: Camera3D
## World-space velocity direction (for the flight path marker); null = along the nose.
var velocity_dir: Variant = null
## Terrain height (world z, m) at world (x, y), for the waypoint marker (FUN_00402080); set by the flight scene.
var host_ground: Callable

## The original HUD raster font (hud.fnt, 6x8): the cockpit does not use it (docs/mfd.md §2); kept for the
## weapon symbols' text.
var hud_font: FontFile
## The unclipped layer: tapes, boxes and the text block.
var outer: Control
var cut: Control  # outer's clipping parent (ours, the Real HUD)
## Arial h10 w5 (renderer +0x57c, the GDI texts) and its horizontal squeeze to the 5 px average width.
var _arial: Font
var _arial_squeeze := 1.0
## The 5x5 sprite font (FUN_00525890, mfds.bmp; recoloured to the HUD colour, FUN_0052d680): per glyph x
## the lit pixels.
var _glyphs := {}
var _glyph_tex: Texture2D
## HUD centre in local pixels and the ui scale, set by _layout.
var _c := Vector2.ZERO
var _s := 1.0
## The canvas units per physical pixel (1 / the window's content scale and the canvas's own scale; 0.5 on a 2×
## display scale): the pen's and the dots' least width, the halo's and the texts' raster size are physical pixels, so
## the HUD draws as crisp, as thin and as large (in degrees) at every display scale (docs/real-hud.md "Display scale").
var _dot := 1.0
## The ladder's labels of this frame ([top-right, text]): the sprite pass is not clipped (drawn by `outer`).
var _ladder_labels := []
## The gun pipper of this frame ({p (HUD px), arc (range arc angle, 0 none)} or {}): the sprite is only clipped to
## the screen (FUN_0052da80), so it is drawn by `outer`.
var _pipper_at := {}
## The Real HUD (IafRealHud) and its primitives of this frame ({field, outer} packed, IafRealHud.frame_packed; {} with
## the original HUD). With IAF_AI_CHECK=1 a second one runs IafRealHud.frame on the same input, compared as rule "hud".
var _real_hud = null
var _real_old = null
var _real := {}
var _real_frame := -1
## The input of this frame's Real HUD (its named points: fpm, gun_cross, target.at, weapons.pipper …; the guide shots'
## annotations, iaf-reborn/setup/guide_shots.gd).
var _real_in := {}


func _ready() -> void:
	_glow = Settings.hud_daylight()
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_font = load_original_font("hud")
	outer = Control.new()
	outer.name = "HudOuter"
	outer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	outer.draw.connect(_draw_outer)
	# Ours: outer's parent, the cockpit's size; with the Real HUD it ends at the panel's top edge and clips.
	cut = Control.new()
	cut.name = "HudCut"
	cut.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cut.add_child(outer)
	get_parent().add_child.call_deferred(cut)


func _process(_delta: float) -> void:
	if outer != null:
		outer.visible = visible
		outer.queue_redraw()
		# Ours: the Real HUD (not the F-35I's helmet) is cut at the panel's top edge, so the glareshield hides what
		# falls below the glass, as on the real jet. The original HUD draws over the panel.
		# Not while looking aside: the DASH helmet sight draws in this layer and is not on the glass. The 3D cockpit
		# masks the HUD to its combiner glass instead (cockpit.hud_clip).
		var real: bool = (
			cockpit != null
			and not cockpit.three_d()
			and Settings.hud_style == "real"
			and not ClassDB.class_call_static("IafRealHud", "helmet_only", cockpit.real_hud_key())
			and not cockpit.dash()
		)
		cut.clip_contents = real
		if cockpit != null:
			cut.size = Vector2(cockpit.size.x, cockpit.panel_top() if real else cockpit.size.y)


## Loads a HUD / display raster font (BMFont, Settings.hud_font_path: the original's converted by `iaf-convert fonts`),
## scalable; a .ttf / .otf there (Modern IAF's) as an outline font.
static func load_original_font(name: String) -> FontFile:
	var path: String = Settings.hud_font_path(name)
	var f := FontFile.new()
	if path.get_extension() != "fnt":
		return f if f.load_dynamic_font(path) == OK else null
	if f.load_bitmap_font(path) != OK:
		return null
	f.fixed_size_scale_mode = TextServer.FIXED_SIZE_SCALE_ENABLED
	f.antialiasing = TextServer.FONT_ANTIALIASING_NONE
	return f


func _layout() -> void:
	# The symbology field, from the HUD section (distances from the HUD centre).
	var h: Dictionary = cockpit.layout.HUD
	var s: float = cockpit.ui_scale()
	# The HUD centre (cx, cy): on the panned panel, or the helmet display's fixed point.
	var centre: Vector2 = cockpit.hud_centre_screen() - cockpit.position
	position = centre - Vector2(h.LeftBorder, h.TopBorder) * s
	size = Vector2(h.LeftBorder + h.RightBorder, h.TopBorder + h.BottomBorder) * s
	_c = Vector2(h.LeftBorder, h.TopBorder) * s
	_s = s
	var k := (get_viewport().get_final_transform() * get_global_transform_with_canvas()).get_scale().x
	_dot = 1.0 / k if k > 0.0 else 1.0
	if outer != null:
		outer.position = position
		outer.size = size


## HUD key with the exe's default (FUN_0051ff70 GetPrivateProfileInt defaults).
func _key(k: String, default: float) -> float:
	return float(cockpit.layout.get("HUD", {}).get(k, default))


## The HUD mode S+0xfec (the weapon handler's; 0 NAV without weapons).
func _mode() -> int:
	return int(cockpit.weapons.get("hud_mode", 0))


## HUD damage (system flag 12, S+0x5c0): the HUD pass FUN_00530b70 returns at once, so nothing of the HUD is drawn
## (symbols, helmet repeater, I-mode marks; docs/damage.md §5.3).
func hud_failed() -> bool:
	var f: Array = cockpit.damage_flags
	return f.size() > 12 and bool(f[12])


func _draw() -> void:
	if cockpit == null or cockpit.layout.is_empty() or hud_failed():
		return
	if cockpit.helmet_dark() and cockpit.dash():
		return  # the HMCS switched off, or blanked looking into the cockpit: the helmet display dark
	_layout()
	var s: float = cockpit.ui_scale()
	var st: Dictionary = cockpit.state
	var font: Font = hud_font if hud_font != null else get_theme_default_font()
	var fs := int(8 * s)
	var w := _pen(s)
	var gun: Vector2 = gun_cross() - position
	_ladder_labels.clear()
	_pipper_at = {}
	# The helmet display (R+0x2788): no ladder / marker, ILS, gun cross, mode 3–6 aiming symbols.
	var dash: bool = cockpit.dash()

	# The Real HUD (docs/real-hud.md): the jet's own symbology instead of the original's; a jet without a HUD (the
	# F-4E's and the Mirage's gunsights) shows its reticle only. The ILS (but on the F-15 / Lavi, which draw their own),
	# the BORE cross and the TV / HARM diamonds stay.
	var real := real_hud()
	if not real.is_empty():
		# A gunsight's reticle (the F-4E's, the Mirage's) is not cut to the original HUD's field: the outer layer draws it.
		if real.sight:
			return
		_draw_prims(self, real.field, w, real.colour)
		if _mode() == 0 and cockpit.gear_handle_down and not dash and not real_ils(cockpit.real_hud_key()):
			_draw_ils(st, w)
		if _mode() in [7, 8]:
			_draw_weapons(s, w, gun, dash)
		if int(cockpit.radar.get("mode", 0)) == 3:
			_ln(self, Vector2(-30, 0), Vector2(30, 0), w)
			_ln(self, Vector2(0, -20), Vector2(0, 20), w)
		return
	# Ladder (ShowHorizon, R+0x2234) and flight path marker (FUN_00538c90).
	if camera != null and not dash:
		var fpm = _fpm_position()
		if _key("ShowHorizon", 1) != 0:
			if Settings.hud_ladder == "conformal":
				_draw_conformal_ladder(st, s, w, font, fs)
			elif fpm != null:
				_draw_ladder(fpm, st, s, w, font, fs)
		if fpm != null and Rect2(Vector2.ZERO, size).has_point(fpm):
			_draw_fpm(fpm, s, w)

	# NAV: the ILS with the gear handle down (FUN_005309a0).
	if _mode() == 0 and cockpit.gear_handle_down and not dash:
		_draw_ils(st, w)

	_draw_weapons(s, w, gun, dash)
	# FUN_0052f690, every HUD mode: the target box, the gun cross with the gear handle up (GunRetPositionY:
	# −4..+5 across, −5..+10 down; not on the helmet display), the waypoint marker in NAV and the air-to-ground modes.
	_draw_target_box(s, w)
	# The radar in BORE (S+0xa04 = 3): a cross on the HUD centre, ±30 px across, ±20 px up / down.
	if int(cockpit.radar.get("mode", 0)) == 3:
		_ln(self, Vector2(-30, 0), Vector2(30, 0), w)
		_ln(self, Vector2(0, -20), Vector2(0, 20), w)
	# The break X (S+0x1024, FUN_0044fe30: the pull-up dive or the lock inside the DLZ min): ±30 px on the HUD centre.
	if cockpit.weapons.get("break_x", false):
		_ln(self, Vector2(-30, -30), Vector2(30, 30), w)
		_ln(self, Vector2(30, -30), Vector2(-30, 30), w)
	if not cockpit.gear_handle_down and not dash:
		var g := (gun - _c) / s
		_ln(self, g + Vector2(-4, 0), g + Vector2(5, 0), w)
		_ln(self, g + Vector2(0, -5), g + Vector2(0, 10), w)
	_draw_waypoint_marker(w)


## The ILS deviation lines (FUN_005309a0).
func _draw_ils(st: Dictionary, w: float) -> void:
	if not st.has("ils"):  # the F-16's ILS receiver off
		return
	var il := ils_lines(st.get("ils", Vector2.ZERO), _field(), not Settings.hud_subpixel())
	var hx: float = 16
	_ln(self, Vector2(-hx, il.y), Vector2(hx, il.y), w)
	_ln(self, Vector2(-hx, il.y - 1), Vector2(-hx, il.y + 2), w)
	_ln(self, Vector2(hx, il.y - 1), Vector2(hx, il.y + 2), w)
	_ln(self, Vector2(il.x, -hx), Vector2(il.x, hx), w)
	_ln(self, Vector2(il.x - 1, -hx), Vector2(il.x + 2, -hx), w)
	_ln(self, Vector2(il.x - 1, hx), Vector2(il.x + 2, hx), w)


## The field in original pixels from the HUD centre: Rect2(−LeftBorder, −TopBorder, L + R, T + B).
## The HUD's field (original pixels from its centre; the HUD repeater fits it, shared/cockpit/f15/hud.gd).
func field() -> Rect2:
	return _field()


func _field() -> Rect2:
	var l := _key("LeftBorder", 98)
	var t := _key("TopBorder", 70)
	return Rect2(-l, -t, l + _key("RightBorder", 98), t + _key("BottomBorder", 70))


# --- drawing primitives: original pixels from the HUD centre -----------------------------------------


## The colour every symbol draws in: the Real HUD frame's own colour (the F-35 helmet's and the DASH's green) when it
## sets one, so the ILS, weapon and BORE symbols drawn over it match; else the HUD's colour (H cycles it). Ours, the
## Real HUD at the cockpit's night: its greens no darker than REAL_NIGHT_GREEN (the run's first colour, the darkest,
## all but vanished against the night sky; a real HUD's brightness follows the scene).
func _hc() -> Color:
	var real := real_hud()
	var c = real.get("colour")
	if c != null:
		return c
	if _glow:
		return p43(Settings.hud_brightness * vid_brt(), mode_light(Settings.hud_brt_switch, cockpit.daylight))
	var h: Color = cockpit.hud_colour()
	if cockpit.night and not real.is_empty() and h.r == 0.0 and h.g < REAL_NIGHT_GREEN.g:
		return REAL_NIGHT_GREEN
	return h


## The Real HUD's darkest green at night (cockpit.gd HUD_COLOURS' fifth).
const REAL_NIGHT_GREEN := Color8(0, 0x88, 0)


## Ours, the F-15I's VID BRT knob on the HUD control panel: its factor on the symbols and the raster (1 elsewhere).
func vid_brt() -> float:
	return float(cockpit.mpd.hud_ctl().brt) if cockpit.mpd != null else 1.0


# --- Modern IAF's HUD light (Settings.hud_daylight; docs/real-hud.md "Modern IAF's HUD light") ---------------------

## The F-16's CRT phosphor, P43: a narrow line at 543 nm; its nearest sRGB colour (inferred from the CIE 1931
## chromaticity of 543 nm, just outside the gamut beside the green primary).
const P43_GREEN := Color8(40, 255, 50)
## The night floor: the brightness the HUD falls to in the dark (REAL_NIGHT_GREEN's, 136 / 255), unless set dimmer.
const NIGHT_LEVEL := 136.0 / 255.0
## The dimmest level (the HUD key's first eighth): the Preferences slider's 0 still shows the symbols.
const MIN_LEVEL := 0.125
## The halo drawn under every stroke: one physical px wider on each side, at HALO_ALPHA (a collimated stroke's faint
## glow).
const HALO_ALPHA := 0.22
## Ours, Modern IAF's F-16s: the ICP's CONT wheel (cockpit3d.gd DISPLAY_KNOBS), 1 at rest; turned down, the halo rises
## toward the stroke, to CONT_HALO at 0: the symbols' edges wash out (a stand-in: the real CONT sets the contrast of the
## HUD's infrared picture, which the sim does not draw; inferred).
var contrast := 1.0
const CONT_HALO := 0.6
## True with hud_daylight: the halo and the colour.
var _glow := false


## The HUD's colour at `level` (0..1, Settings.hud_brightness) and `daylight` (0 night .. 1 day, daylight()): the P43
## green at the level by day, falling to the night floor (or the level, if dimmer) in the dark, like the F-16's AUTO
## brightness following the ambient light.
static func p43(level: float, light: float) -> Color:
	var day := clampf(level, MIN_LEVEL, 1.0)
	var k := lerpf(minf(NIGHT_LEVEL, day), day, clampf(light, 0.0, 1.0))
	return Color(P43_GREEN.r * k, P43_GREEN.g * k, P43_GREEN.b * k)


## The light the HUD's brightness follows with the DAY / AUTO BRT / NIGHT switch at `mode`
## (Settings.hud_brt_switch): DAY full day, AUTO the scene's `daylight`, NIGHT the night floor.
static func mode_light(mode: int, daylight: float) -> float:
	return [1.0, daylight, 0.0][clampi(mode, 0, 2)]


## The scene's daylight for the HUD's brightness (0..1) from TimeOfDay.sun: 0 at night, rising with the sun to 1 at
## 10° above the horizon (inferred: a photocell saturates once the sky is bright).
static func daylight(sun: Dictionary) -> float:
	if sun.is_empty() or sun.get("night", false):
		return 0.0
	return clampf(-float(sun.dir.z) / sin(deg_to_rad(10.0)), 0.0, 1.0)


## The stroke width in px at ui scale `s`: the original's 0.6 px per HUD pixel, at least one physical px (both games).
func _pen(s: float) -> float:
	return maxf(_dot, 0.6 * s)


## The halo's width under a stroke `w` wide: HALO_SIDE more on each side (an angle, as the stroke's), at least one
## physical px.
func _halo_w(w: float) -> float:
	return w + 2.0 * _halo_side()


## HUD px (the original 640 x 480 screen's: 1.46 mrad) the halo reaches out of a stroke on each side: one px in the 85°
## view across 2,560 px.
const HALO_SIDE := 0.5


func _halo_side() -> float:
	return maxf(_dot, HALO_SIDE * _s)


func _halo(c: Color) -> Color:
	return Color(c, c.a * lerpf(CONT_HALO, HALO_ALPHA, contrast))


func _pt(p: Vector2) -> Vector2:
	return _c + p * _s


func _ln(ci: CanvasItem, a: Vector2, b: Vector2, w: float) -> void:
	if _glow:
		ci.draw_line(_pt(a), _pt(b), _halo(_hc()), _halo_w(w), true)
	ci.draw_line(_pt(a), _pt(b), _hc(), w)


func _poly(ci: CanvasItem, pts: Array, w: float) -> void:
	var out := PackedVector2Array()
	for p in pts:
		out.append(_pt(p))
	if _glow:
		ci.draw_polyline(out, _halo(_hc()), _halo_w(w), true)
	ci.draw_polyline(out, _hc(), w)


## The 5x5 sprite font's lit pixels per glyph x (letters at (132,850), digits and symbols at (132,840) of
## mfds.bmp; every pixel but the colour key is lit, FUN_0052d680).
func _glyph(x: int) -> PackedVector2Array:
	var t: Texture2D = cockpit.tex.get("MFDS")
	if t != _glyph_tex:
		_glyphs.clear()
		_strokes.clear()
		_glyph_tex = t
	if _glyphs.has(x):
		return _glyphs[x]
	var px := PackedVector2Array()
	var img: Image = t.get_image() if t != null else null
	if img != null:
		if img.is_compressed():
			img.decompress()
		var a: float = cockpit.layout.get("image_scale", 1)
		var src := Vector2(132 + x, 850) if x < 130 else Vector2(132 + x - 130, 840)
		for yy in 5:
			for xx in 5:
				var c := img.get_pixel(int((src.x + xx + 0.5) * a), int((src.y + yy + 0.5) * a))
				if c.a > 0.5 and not (c.r < 0.1 and c.g > 0.9 and c.b > 0.9):
					px.append(Vector2(xx, yy))
	_glyphs[x] = px
	return px


## Sprite text with its top-left at `p` (FUN_00525a30), or ending at p.x when `right` (FUN_00525920). Ours
## draws each glyph's pixels as antialiased strokes between neighbouring lit pixels (same shapes, crisp at a
## non-integer scale; the 1998 pixels drawn as squares came out uneven, docs/deviations.md). The whole string is one
## draw_multiline (a call per segment and per pixel cost ≈ 6 ms a frame for the HUD's text); every lit pixel is also a
## short stroke of its own, the joint.
func _sprite(ci: CanvasItem, p: Vector2, text: String, right := false) -> void:
	var x0 := p.x - (5 * text.length() if right else 0)
	var wd := maxf(_s * 0.95, _dot)
	var j := Vector2(0.5 * wd / _s * 0.5, 0.0)
	var pts := PackedVector2Array()
	for i in text.length():
		var o := Vector2(x0 + 5 * i + 0.5, p.y + 0.5)
		var g: Array = _glyph_strokes(Mfd._glyph_x(text[i]))
		for seg in g[0]:
			pts.append(_pt(o + seg[0]))
			pts.append(_pt(o + seg[1]))
		for q in g[1]:
			pts.append(_pt(o + q - j))
			pts.append(_pt(o + q + j))
	if not pts.is_empty():
		ci.draw_multiline(pts, _hc(), wd, true)


## A glyph as strokes: [segments between 8-neighbouring lit pixels (a diagonal only where no orthogonal step
## joins the two), every lit pixel as a round joint].
var _strokes := {}


func _glyph_strokes(x: int) -> Array:
	if _strokes.has(x) and _glyph_tex == cockpit.tex.get("MFDS"):
		return _strokes[x]
	var px: PackedVector2Array = _glyph(x)
	var lit := {}
	for q in px:
		lit[q] = true
	var segs := []
	for q in px:
		for d in [Vector2(1, 0), Vector2(0, 1), Vector2(1, 1), Vector2(-1, 1)]:
			if not lit.has(q + d):
				continue
			if d.x != 0 and d.y != 0 and (lit.has(q + Vector2(d.x, 0)) or lit.has(q + Vector2(0, d.y))):
				continue
			segs.append([q, q + d])
	_strokes[x] = [segs, px]
	return _strokes[x]


## GDI text in Arial h10 w5 at baseline `p` (TA_BASELINE; TA_RIGHT when `right`), `size` times that (a Real HUD text's).
func _gdi(ci: CanvasItem, p: Vector2, text: String, right := false, colour = null, size := 1.0) -> void:
	var box := gdi_box(p, text, right, size)
	if box.size.y <= 0.0:
		return
	ci.draw_set_transform(Vector2(box.position.x, _pt(p).y), 0.0, Vector2(_arial_squeeze, 1.0) * _dot * size)
	var col: Color = colour if colour != null else _hc()
	if _glow:
		# The font's raster px: the halo's reach outside the glyph, at any size.
		var o := maxi(2, roundi(2.0 * _halo_side() / _dot / size))
		ci.draw_string_outline(_arial, Vector2.ZERO, text, HORIZONTAL_ALIGNMENT_LEFT, -1, _gdi_size(), o, _halo(col))
	ci.draw_string(_arial, Vector2.ZERO, text, HORIZONTAL_ALIGNMENT_LEFT, -1, _gdi_size(), col)
	ci.draw_set_transform(Vector2.ZERO)


## The characters whose average width is the text's 5 px cell (_gdi_size).
const AVG_CHARS := "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ"


func _gdi_size() -> int:
	var em := 10.0 / 1.15
	if _arial == null:
		_arial = Settings.display_font("hud")
		var avg := (
			(_arial.get_string_size(AVG_CHARS, HORIZONTAL_ALIGNMENT_LEFT, -1, 100).x) / AVG_CHARS.length() / 100.0 * em
		)
		_arial_squeeze = 5.0 / avg
	return int(round(em * _s / _dot))  # physical px: _gdi draws it scaled by _dot


## The box `_gdi` fills with `text` at `size` (the layer's pixels): its drawn width, from the baseline up a capital's
## height (Arial's 0.716 em); empty when too small to draw. The guide pictures aim their arrows at it.
func gdi_box(p: Vector2, text: String, right := false, size := 1.0) -> Rect2:
	var fs := _gdi_size()
	if fs < 1:
		return Rect2()
	var at := _pt(p)
	var wd: float = _arial.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x * _arial_squeeze * _dot * size
	if right:
		at.x -= wd
	var cap := 0.716 * fs * _dot * size
	return Rect2(at - Vector2(0, cap), Vector2(wd, cap))


## The box a Real HUD text primitive is drawn in (as _draw_prims places it).
func prim_text_box(q: Dictionary) -> Rect2:
	var at: Vector2 = q.at
	var size := float(q.get("size", 1.0))
	if int(q.align) == 1:
		at.x += 2.5 * size * String(q.text).length()
	return gdi_box(at, q.text, int(q.align) != 0, size)


# --- the unclipped layer -----------------------------------------------------------------------------


func _draw_outer() -> void:
	if cockpit == null or cockpit.layout.is_empty() or not visible or hud_failed():
		return
	var st: Dictionary = cockpit.state
	var w := _pen(_s)
	var f := _field()
	var mode := _mode()
	var dash: bool = cockpit.dash()
	var scales := _key("ShowLRScales", 1) != 0 and not dash
	var nav := nav_cues(st, cockpit.nav_waypoints(), cockpit.current_waypoint)
	var vy := -_key("VertSclOffY", 150)
	var gear: bool = cockpit.gear_handle_down

	for l in _ladder_labels:
		_sprite(outer, l[0], l[1], true)
	if not _pipper_at.is_empty():
		_draw_pipper(_pipper_at.p, float(_pipper_at.arc), w)
	if cockpit.imode:
		_draw_imode(w)
	var real := real_hud()
	if not real.is_empty():
		_draw_prims(outer, real.field if real.sight else real.outer, w, real.colour)
		return
	if mode in [1, 2, 7] and not cockpit.radar.get("lock", {}).is_empty():
		_draw_range_scale(f, w)

	# Altitude (FUN_005381c0) on the right edge.
	var at := alt_value(st, mode, gear)
	var x := f.end.x
	_gdi(outer, Vector2(x + 43, vy + 4), at[1], true)
	_poly(
		outer,
		[Vector2(x, vy - 6), Vector2(x + 34, vy - 6), Vector2(x + 34, vy + 6), Vector2(x, vy + 6), Vector2(x, vy - 6)],
		w
	)
	if scales:
		var sc := alt_scale(at[0])
		_ln(outer, Vector2(x, vy - 51), Vector2(x, vy + 51), w)
		for t in sc.ticks:
			_ln(outer, Vector2(x, vy + t[0]), Vector2(x + t[1], vy + t[0]), w)
		for l in sc.labels:
			_sprite(outer, Vector2(x + 25, vy + l[0] - 7), l[1], true)

	# Speed (FUN_005386c0) on the left edge.
	var v := speed_value(st, mode, gear)
	x = f.position.x
	if v.size() > 0:
		_gdi(outer, Vector2(x - 2, vy + 4), v[1], true)
	_poly(
		outer,
		[Vector2(x, vy - 6), Vector2(x - 34, vy - 6), Vector2(x - 34, vy + 6), Vector2(x, vy + 6), Vector2(x, vy - 6)],
		w
	)
	if scales:
		var sv: float = v[0] if v.size() > 0 else 0.0
		var sc := speed_scale(sv, nav.req_kt if mode != 3 else null)
		_ln(outer, Vector2(x, vy - 51), Vector2(x, vy + 51), w)
		if sc.caret != null:
			var c: float = sc.caret
			_poly(outer, [Vector2(x + 4, vy - c - 3), Vector2(x + 1, vy - c), Vector2(x + 5, vy - c + 4)], w)
		for t in sc.ticks:
			_ln(outer, Vector2(x, vy + t[0]), Vector2(x - t[1], vy + t[0]), w)
		for l in sc.labels:
			_sprite(outer, Vector2(x - 3, vy + l[0] - 7), l[1], true)

	# Heading tape (FUN_00537cd0) on the top edge; the helmet display has the DASH symbol instead.
	if dash:
		for line in dash_symbol(st.pitch, st.roll, _dash_steady()):
			_poly(outer, line, w)
		outer.draw_arc(_pt(Vector2.ZERO), 2.0 * _s, 0, TAU, 16, _hc(), w)
	else:
		var y0 := f.position.y
		var ht := heading_tape(cockpit.true_deg(st.heading), cockpit.true_deg(nav.bearing_deg))
		_ln(outer, Vector2(-57, y0), Vector2(57, y0), w)
		_ln(outer, Vector2(0, y0), Vector2(0, y0 + 4), w)
		_poly(outer, [Vector2(-11, y0), Vector2(-11, y0 - 12), Vector2(11, y0 - 12), Vector2(11, y0)], w)
		_gdi(outer, Vector2(-8, y0 - 2), ht.box)
		var cx: float = ht.caret
		_poly(outer, [Vector2(cx - 3, y0 + 4), Vector2(cx, y0 + 1), Vector2(cx + 4, y0 + 5)], w)
		for tx in ht.ticks:
			_ln(outer, Vector2(tx, y0), Vector2(tx, y0 - 2), w)
		for l in ht.labels:
			_sprite(outer, Vector2(l[0] + 6, y0 - 7), l[1], true)

	# The text block (FUN_0052ef20 pass 3): three rows each side, 7 px apart from the centre + TxtOffY.
	var rows := text_block(st, mode, nav, cockpit.weapons, cockpit.radar, cockpit.twin_engines, cockpit.damage_flags)
	var tx0 := _key("TxtOffX", 30)
	var ty0 := _key("TxtOffY", 80)
	for i in 3:
		_sprite(outer, Vector2(-tx0, ty0 + 7 * i), rows[i])
		_sprite(outer, Vector2(tx0, ty0 + 7 * i), rows[3 + i], true)
	# Ours: a released GPS bomb's time to impact in a fourth row under the right column (docs/weapons.md §13.3).
	var tti = cockpit.weapons.get("gps_tti")
	if tti != null:
		var t := ceili(clampf(float(tti), 0.0, 5999.0))
		_sprite(outer, Vector2(tx0, ty0 + 21), "TTI %d:%02d" % [floori(t / 60.0), t % 60], true)


## The range scale (FUN_005397a0, docs/weapons.md §12.4) at the field's right edge − 4, 50 px above the centre, 66 px
## high over the radar range: the DLZ bracket, the lock's range caret with the closure "%3dK" (×2 as the radar page's)
## and the range "%3d" above.
## I-mode (FUN_0052fcc0 from FUN_0052f690, S+0xe68): per gathered aircraft a line in the HUD colour from the circle of
## radius h (the 3D view's half height) round the view's centre in toward it, and a filled 7 × 6 square on the circle,
## blue for a friend and red for an enemy (`IafImode.marks`). Clipped only to the screen, over the panel.
func _draw_imode(w: float) -> void:
	var h := int(cockpit.view_bottom())
	var o: Vector2 = (
		cockpit.projection_centre() - cockpit.position - outer.position - Vector2(320, floori(h / 2.0)) * _s
	)
	for m in IafImode.marks(cockpit.imode_entries, h):
		var at := Vector2(m.at)
		outer.draw_line(o + at * _s, o + Vector2(m.to) * _s, _hc(), w)
		outer.draw_rect(Rect2(o + (at - Vector2(3, 3)) * _s, Vector2(7, 6) * _s), Color.BLUE if m.friend else Color.RED)


func _draw_range_scale(f: Rect2, w: float) -> void:
	var rd: Dictionary = cockpit.radar
	var nm: float = Mfd.RADAR_RANGES[clampi(int(rd.get("idx", 1)), 1, 6) - 1]
	var r: Vector3i = ClassDB.class_call_static(
		"IafRelease", "range_scale", 66, nm, rd.get("dlz", []), float(rd.lock.dist)
	)
	var x := f.end.x - 4.0
	var y := -50.0
	_poly(outer, [Vector2(x - 2, y), Vector2(x, y), Vector2(x, y + 66), Vector2(x - 3, y + 66)], w)
	_poly(
		outer, [Vector2(x + 1, y + r.x), Vector2(x - 2, y + r.x), Vector2(x - 2, y + r.y), Vector2(x + 2, y + r.y)], w
	)
	_poly(outer, [Vector2(x - 6, y + r.z - 2), Vector2(x - 4, y + r.z), Vector2(x - 7, y + r.z + 3)], w)
	_sprite(outer, Vector2(x - 7, y + r.z - 2), "%3dK" % int(float(rd.get("closure", 0.0)) * 1.9427955), true)
	_sprite(outer, Vector2(x, y - 8), "%3d" % int(nm), true)


# --- the Real HUD (ours, Extras > HUD) ---------------------------------------------------------------------


## The real FCR's ACM pattern for the Real HUD (docs/radar.md §9.3): 1 the 10 × 60, 2 SLEW, 3 BORE; -1 none (no
## real FCR, a lock, not ACM).
static func _acm_cue(rd: Dictionary) -> int:
	var real: Dictionary = rd.get("real", {})
	if real.is_empty() or not bool(rd.get("emit", false)):
		return -1
	match int(rd.get("mode", 0)):
		6:
			return int(real.acm) if int(real.acm) > 0 else -1
		3:
			return 3
	return -1


## SLEW's patch centre [az, el] (deg; the volume's middle).
static func _acm_at(rd: Dictionary) -> Vector2:
	var v: Vector4 = rd.get("real", {}).get("volume", Vector4.ZERO)
	return Vector2((v.x + v.y) / 2.0, (v.z + v.w) / 2.0)


## The Real HUD's primitives of this frame ({field, outer, colour, sight}; {} with the original HUD or without a
## camera; on the helmet display only for the F-35, whose display is its helmet), computed once per frame for both
## layers. Inputs: the flight state, the view (horizon, scale, marker, boresight, gun cross), the steerpoint and the
## radar's target projected on the HUD, the weapons' HUD points (seeker, LCOS / strafe / CCIP pipper, MRM steering).
func real_hud() -> Dictionary:
	if Settings.hud_style != "real" or camera == null:
		return {}
	# Looking aside: the helmet-only display (the F-35's: IafRealHud.helmet_only, its aircraft definition's hud) and the
	# DASH of the F-16 / F-15 (docs/real-hud.md "DASH helmet"); the other jets' helmet display stays the original's.
	var dir: String = cockpit.real_hud_key()
	var helmet: bool = ClassDB.class_call_static("IafRealHud", "helmet_only", dir) or real_dash(dir)
	if cockpit.dash() and not helmet:
		# The MiG-23ML has no helmet sight: looking aside its sight (on the glass) pans away and nothing is drawn.
		if Settings.cockpit_folder(dir) == "mig23":
			return {"field": _no_prims, "outer": _no_prims, "colour": null, "sight": true}
		return {}
	var fr := Engine.get_process_frames()
	if fr == _real_frame:
		return _real
	_real_frame = fr
	if _real_hud == null:
		_real_hud = ClassDB.instantiate("IafRealHud")
		if OS.get_environment("IAF_AI_CHECK") == "1":
			_real_old = ClassDB.instantiate("IafRealHud")
	var st: Dictionary = cockpit.state
	var wp: Dictionary = cockpit.weapons
	var rd: Dictionary = cockpit.radar
	var mode := _mode()
	# As a real HUD: the horizon straight ahead is the projected level point along the heading (conformal) while the
	# pitch is within HORIZON_EXACT_DEG. Steeper, it is placed from the heading's point that far from the nose by the
	# rest of the angle along the ladder's up (its roll), at the view centre's scale (5° up from the view direction):
	# linear in degrees, so it holds near and past the vertical (the projected level point, 89° off the nose or behind
	# the eye, would blow up). Placed from the nose at every pitch (before 2026-11-13), the screen's perspective put the
	# horizon above the true one by ~4 % of the pitch looking ahead and ~35 % with the head 40° aside.
	var fwd := -camera.global_basis.z
	var centre := _project(fwd)
	var px_deg := (_project(fwd.rotated(camera.global_basis.x, deg_to_rad(5.0))) - centre).length() / 5.0
	var roll_r := deg_to_rad(float(st.get("roll", 0.0)))
	var pitch := float(st.get("pitch", 0.0))
	var hdg := deg_to_rad(float(st.get("heading", 0.0)))
	var e := clampf(0.0, pitch - HORIZON_EXACT_DEG, pitch + HORIZON_EXACT_DEG)
	var e_r := deg_to_rad(e)
	var anchor := _project(Vector3(sin(hdg) * cos(e_r), sin(e_r), -cos(hdg) * cos(e_r)))
	var horizon := anchor - Vector2(-sin(roll_r), -cos(roll_r)) * e * px_deg
	var fpm = _fpm_position()
	var gun: Vector2 = (gun_cross() - position - _c) / _s
	# The steerpoints: the route and Modern IAF's markpoints (cockpit.gd steer_route) where the INS puts them
	# (steer_points), none until the INS navigates.
	var route: Array = cockpit.steer_points() if cockpit.ins_nav() else []
	var nav := nav_cues(st, route, cockpit.steer_index())
	var steer := {}
	if not route.is_empty():
		var i := clampi(cockpit.steer_index(), 0, route.size() - 1)
		var wpt: Dictionary = route[i]
		var z := 0.0
		if host_ground.is_valid():
			var g = host_ground.call(wpt.world.x, wpt.world.y)
			z = float(g) if g != null else 0.0
		var minutes := float(nav.minutes)
		steer = {
			"number": int(wpt.get("number", i + 1)),
			"bearing": cockpit.true_deg(nav.bearing_deg),
			"dist_m": float(nav.dist_nm) / M_TO_NM,
			"eta_s": minutes * 60.0 if minutes < 1000.0 / 60.0 else null,
			"at": _hud_point(Vector3(wpt.world.x, wpt.world.y, z), true)
		}
	# The F-15C Baz: the steering mode knob picks the window's source (cockpit.gd steering).
	var steering: String = cockpit.steering()
	if steering in ["TCN", "ILS-T"]:
		var tcn: Dictionary = cockpit.ufc.tacan(cockpit.ufc_nav())
		var gs := float(st.get("ground_kt", 0.0)) / MS_TO_KT
		steer = (
			{}
			if tcn.is_empty()
			else {
				"number": 0,
				"bearing": float(tcn.bearing),
				"dist_m": float(tcn.range_m),
				"eta_s": float(tcn.range_m) / gs if gs > 5.0 and float(tcn.range_m) > 0.0 else null,
				"at": null
			}
		)
	var lk: Dictionary = rd.get("lock", {})
	var target := {}
	# Which sensor gives the HUD's target, and whether its range is measured (IafRealHud.target_from).
	var lasing := bool(cockpit.eo.get("lasing", false))
	var radar_ground: bool = not rd.get("real", {}).is_empty() and rd.get("designated", false)
	var pod_at: Variant = cockpit.eo.get("tgp_at")
	var from: Vector2i = ClassDB.class_call_static(
		"IafRealHud", "target_from", not lk.is_empty(), radar_ground, pod_at != null, lasing, cockpit.f15e()
	)
	var ag_ranged: bool = from.y == 1
	if from.x == 1:
		target = {
			"range_m": float(lk.dist),
			"closure": float(rd.get("closure", 0.0)),
			"at": _hud_point(lk.pos, true),
			"aspect": lk.get("aspect"),
			# Ours, Modern IAF's F-35I: the lock's combat ID (ews.gd state.ident) in its helmet.
			"ident": cockpit.ews.get("ident", {}).get(lk.get("key", ""))
		}
	elif from.x > 1:
		# Ours, the real FCR's designated ground point (docs/radar.md §9.7), or the targeting pod's aim point once it
		# tracks off the SPI (modern-iaf/docs/weapons.md §7.2): its TD box and slant range.
		var dp: Vector3 = pod_at if from.x == 3 else rd.desig
		var dist := 0.0
		if camera != null and host_world_to_scene.is_valid():
			dist = camera.global_position.distance_to(host_world_to_scene.call(dp))
		target = {"range_m": dist, "closure": 0.0, "at": _hud_point(dp, true)}
	var pip = null
	if mode == 4 and wp.get("pipper") != null:
		pip = _hud_point(wp.pipper, false)
	elif mode in [5, 6] and wp.get("ag", {}).get("pipper") != null:
		pip = _hud_point(wp.ag.pipper, false)
	# The delayed CCIP (the impact point below the HUD): the time to go, the target under the HUD-edge pipper,
	# designated while Space holds it (docs/weapons.md §9.4).
	var ag: Dictionary = wp.get("ag", {})
	# Ours: a GPS bomb with coordinates (docs/weapons.md §13.3): its TD box, steering line and LAR, drawn by the jet's
	# Real HUD.
	var gps: Dictionary = ag.get("gps", {}) if mode in [5, 6] else {}
	var gps_cue := {}
	if gps.get("designated", false):
		gps_cue = gps.lar.duplicate()
		gps_cue.pre = gps.pre
		gps_cue.at = _hud_point(gps.aim, true)
	# Ours, Modern IAF's F-16 release submodes (modern-iaf/docs/weapons.md §9): CCRP / DTOS / LADD / MAN's cues and LOW
	# replace the delayed CCIP's; the TD box at the target, MAN's primary reticle at DEPR RET PRI.
	var dl: Dictionary = ag.get("delivery", {}) if mode in [5, 6] and gps.is_empty() else {}
	var delivery := {}
	if not dl.is_empty():
		delivery = {
			"submode": dl.submode,
			"td": _hud_point(dl.target, true) if dl.get("target") != null else null,
			"designated": dl.get("designated", false),
			"ttr": dl.get("ttr"),
			"pull_up": dl.get("pull_up"),
			"low": dl.get("low", false),
			"min_release_ft": float(dl.get("min_release_m", 0.0)) / 0.3048,
			# The F-15I has no DEPR RET switch: its DIRECT / MANUAL reticle always sits at the UFC's HUD RET.
			"man_mr": cockpit.depr_mr if cockpit.mpd != null or int(cockpit.hud_panel.get("depr", 2)) == 1 else null
		}
	var delay_on: bool = (
		mode in [5, 6]
		and ag.get("pipper") != null
		and ag.get("off", false)
		and String(dl.get("submode", "CCIP")) == "CCIP"
	)
	var lcos = null
	if mode == 3 and wp.get("pipper") != null:
		lcos = gun + Vector2(wp.pipper.x, wp.pipper.y)
	# The radar altimeter powered by its RDR ALT switch (cockpit.up; modern-iaf/docs/cockpit.md §5.2): off, no radar
	# altitude (the Real HUD's R row and the cues that read it).
	var agl = st.get("agl_ft") if cockpit.up("rdr_alt") else null
	# Ours: an AIM-9X / Python 5's helmet cues (docs/real-hud.md "DASH helmet"): the seeker's target on the view.
	var hobs: Dictionary = wp.get("hobs", {}).duplicate()
	if hobs.get("pos") != null:
		hobs.at = _hud_point(hobs.pos, true)
	_real_in = {
		"cockpit": dir,
		"time": st.get("time", 0.0),
		"off_boresight": helmet and cockpit.dash(),
		# The helmet display dark (IafRealHud): the HMCS off, Modern IAF's night-vision goggles down.
		"helmet_off": cockpit.helmet_dark(),
		"goggles_down": cockpit.goggles != null and cockpit.goggles.down(),
		"head_view": (centre - _c) / _s,
		"head_rel":
		Vector2(
			wrapf(rad_to_deg(atan2(fwd.x, -fwd.z)) - float(st.get("heading", 0.0)), -180.0, 180.0),
			rad_to_deg(asin(clampf(fwd.y, -1.0, 1.0))) - pitch
		),
		"head_heading": fposmod(cockpit.true_deg(rad_to_deg(atan2(fwd.x, -fwd.z))), 360.0),
		"kcas": st.get("ias_kt", 0.0),
		"ground_kt": st.get("ground_kt", 0.0),
		"tas_ms": float(st.get("tas_kt", 0.0)) / MS_TO_KT,
		"alt_ft": st.get("alt_ft", 0.0),
		"agl_ft": agl,
		"vs_fpm": st.get("vs_fpm", 0.0),
		"heading": cockpit.true_deg(st.get("heading", 0.0)),
		"pitch": pitch,
		"roll": st.get("roll", 0.0),
		"mach": st.get("mach", 0.0),
		"g": st.get("g", 1.0),
		"fit": _scales_fit(),
		"no_g": cockpit.hud_vi,  # the F-15C's VI master mode (TO 1F-15A-1: the g in every mode but VI)
		"g_limit": cockpit.ows_g if cockpit.ows_g > 0.0 else st.get("g_limit", 9.0),
		"aoa": st.get("aoa", 0.0),
		"gear_down": cockpit.gear_handle_down,
		# The F-15I's UFC DATA 1 selections (IafUfc state f15_speed, f15_ralt): the speed's source, the radar altitude.
		"speed_src": cockpit.ufc_state.get("f15_speed", 0),
		"ralt_off": not cockpit.ufc_state.get("f15_ralt", true),
		# DATA 2's CG selected: the command ground speed under the AoA (IafUfc.cg), null without one.
		"cg_kt": _f15_cg(),
		# Modern IAF's F-16s: the data columns symmetric about the centre (cockpit.json [HUD] DataColumns).
		"columns": _key("DataColumns", 0.0),
		"fuel_lbs": st.get("fuel_lbs", 0.0),
		"bingo_lbs": float(Settings.bingo_lbs),
		"fpm": (fpm - _c) / _s if fpm != null else null,
		"boresight": (cockpit.boresight() - position - _c) / _s,
		"gun_cross": gun,
		"horizon": (horizon - _c) / _s,
		"px_per_deg": px_deg / _s,
		"radar_mode": int(rd.get("mode", 0)),
		"acm": _acm_cue(rd),
		"acm_at": _acm_at(rd),
		# null until the flight state has an ILS reading (a made-up zero would read as on the glide slope).
		"ils":
		(
			ils_lines(st.ils, _field(), not Settings.hud_subpixel())
			if mode == 0 and cockpit.gear_handle_down and st.has("ils") and steering in ["", "ILS-N", "ILS-T"]
			else null
		),
		"steerpoint": steer,
		"steer": steering,
		"target": target,
		# Ours, the real FCR's AGR slant range (m; docs/radar.md §9.7), null without one.
		"agr_m": _agr_m(rd),
		# Ours, the F-15I's APG-70 (docs/f15i.md §4.3): window 14's SNIFF / FLOOD, window 7's target Mach in VI.
		"radar_cue": _apg70_cue(rd),
		"vi_speed_ms": _vi_speed(rd),
		"dlz": rd.get("dlz", []) if not target.is_empty() else [],
		# Ours, the MAW's warnings (ews.gd; the F-35I's DAS in its helmet): [{bearing, label}].
		"maw": cockpit.ews.get("maw", []),
		# Ours, Modern IAF's F-16s: the HUD control panel and the up-front controls (cockpit.gd hud_panel_input).
		"panel": cockpit.hud_panel_input(),
		"weapons":
		{
			"hud_mode": mode,
			"ag_ranged": ag_ranged,
			# Ours, the F-15E's window 20: GUIDED for a bomb with a GPS kit; its height-above-target sensor.
			"guided": Settings.modern_mfds() and not ag.get("gps", {}).is_empty() and mode in [5, 6],
			"hat":
			(
				""
				if not Settings.modern_mfds()
				else (
					"LAS"
					if lasing and ag_ranged
					else "AGR" if (from.x == 2 and ag_ranged) or _agr_m(rd) != null else ""
				)
			),
			"name": wp.get("name", ""),
			"selected": wp.get("total", 0),
			"srm": wp.get("srm", 0),
			"mrm": wp.get("mrm", 0),
			"seeker": wp.get("seeker") if mode == 1 and wp.get("have_missiles", false) else null,
			"lcos": lcos,
			"pipper": pip,
			"steering": _hud_point(wp.mrm_point, false) if mode == 2 and wp.get("mrm_point") != null else null,
			"circle": wp.get("circle", 5.0),
			"shoot": wp.get("shoot", false),
			"delay": float(ag.ttg) if delay_on else null,
			"delay_at": _hud_point(ag.get("target", ag.pipper), false) if delay_on else null,
			"designated": delay_on and ag.get("frozen", false),
			"gps": gps_cue,
			# Ours: the player's last released GPS bomb's time to impact (docs/weapons.md §13.3).
			"tti": wp.get("gps_tti"),
			"hobs": hobs,
			"delivery": delivery,
			# Ours, Modern IAF's jets (modern-iaf/docs/weapons.md §8): the uncaged seeker's large diamond, the post-launch
			# time to active / to impact.
			"srm_track": mode == 1 and bool(wp.get("srm_head", {}).get("tracking", false)),
			"msl_time": wp.get("msl_time"),
			# The F-15E's window 19, the MRM's time to go (modern-iaf/docs/weapons.md §10).
			"mrm_tof": wp.get("mrm_tof"),
			"mrm_tgo": wp.get("mrm_tgo"),
			"mrm_lost": wp.get("mrm_lost", false)
		}
	}
	_real = _real_hud.frame_packed(_field(), _real_in)
	if _real_old != null:
		var o: Dictionary = _real_old.frame(_field(), _real_in)
		var got := _prims_of(_real)
		var ok: bool = o.field == got.field and o.outer == got.outer and o.colour == got.colour and o.sight == got.sight
		load("res://../tests/godot/ai_oracle.gd").OldModel.count("hud", ok, str(_real_in.cockpit))
	# hud_daylight: the helmet displays (the F-35I's HMDS, the DASH) light like the HUD, in P43 at its level (no
	# source gives the HMDS's own hue; docs/real-hud.md "Modern IAF's HUD light").
	if _glow and _real.colour != null and not _real.sight:
		_real.colour = p43(Settings.hud_brightness, cockpit.daylight)
	return _real


## The F-16 ICP's WARN RESET on the Real HUD (IafRealHud.warn_reset; terrain_view.gd command 252).
func real_warn_reset() -> void:
	for h in [_real_hud, _real_old]:
		if h != null:
			h.warn_reset()


## One Real HUD frame of input `i` outside the drawing (tests): IafRealHud.frame's dictionaries; the oracle's twin
## takes the same frame, so the two stay alike.
func real_frame(field: Rect2, i: Dictionary) -> Dictionary:
	if _real_old != null:
		_real_old.frame(field, i)
	return _real_hud.frame(field, i)


## The Real HUD of this frame (real_hud) with its primitives as dictionaries (IafRealHud.prims: {k: "line", a, b},
## {k: "circle" / "dot", c, r}, {k: "arc", c, r, from, sweep}, {k: "text", at, text, align, size}); tests, the guides.
func real_hud_prims() -> Dictionary:
	var r := real_hud()
	return r if r.is_empty() else _prims_of(r)


static func _prims_of(r: Dictionary) -> Dictionary:
	var d := r.duplicate()
	d.field = IafRealHud.prims(r.field)
	d.outer = IafRealHud.prims(r.outer)
	return d


## Ours: the Real HUD's MRM steering dot inside the launch circle it drew last frame (IafRealHud mrm_inside), so the
## shoot cue agrees with the picture; null when this frame's display has no such circle (the original HUD, the DASH,
## no dot): the original's own test applies.
func real_mrm_inside() -> Variant:
	if _real_frame < Engine.get_process_frames() - 2:
		return null
	return _real.get("mrm_inside")


## The Real HUDs (keys: cockpit.real_hud_key) with a Real helmet sight: the IAF F-16C/D's and F-15C/D's Elbit DASH
## (the Ra'am's F-15E HUD too), the MiG-29's Щель-3УМ.
static func real_dash(dir: String) -> bool:
	return Settings.cockpit_folder(dir) in ["f16", "f15", "f15e", "mig29"]


## The jets whose Real HUD is a reticle-only gunsight (the F-4E's LCOSS, the Mirage's CSF, the MiG-23's АСП-17МЛ): a
## few thin lines at their real angular size, drawn with a pen RETICLE_PEN times the HUD's so they stand out against a
## bright sky (about 1 mr wide at the Real view's scale, a reflector reticle's line; inferred).
static func real_reticle(dir: String) -> bool:
	return Settings.cockpit_folder(dir) in ["phantom", "mirage", "mig23"]


const RETICLE_PEN := 1.8
## An empty packed layer (IafRealHud.frame_packed).
static var _no_prims := [PackedByteArray(), PackedFloat64Array(), PackedStringArray()]


## The Real HUDs that draw their own ILS (the F-15's flight director, the F-15E's, the Lavi's needles;
## docs/real-hud.md): the original's ILS lines are not drawn over them.
static func real_ils(dir: String) -> bool:
	return Settings.cockpit_folder(dir) in ["f15", "f15e", "lavi"]


## A world point (X east, Y north, Z up) in HUD pixels from the HUD centre; behind the eye: null, or with `far` a
## point far out in its direction (for symbols held on the field's edge).
func _hud_point(world: Vector3, far: bool) -> Variant:
	if not host_world_to_scene.is_valid():
		return null
	var sp: Vector3 = host_world_to_scene.call(world)
	if camera.is_position_behind(sp):
		if not far:
			return null
		var d := camera.global_basis.inverse() * (sp - camera.global_position)
		return Vector2(d.x, -d.y).normalized() * 10000.0
	return (camera.unproject_position(sp) - global_position - _c) / _s


## Draws Real HUD primitives (one packed layer of IafRealHud.frame_packed, HUD pixels from the HUD centre) on `ci`, in
## `colour` (null: the HUD's).
func _draw_prims(ci: CanvasItem, prims: Array, w: float, colour = null) -> void:
	var col: Color = colour if colour != null else _hc()
	if real_reticle(cockpit.real_hud_key()):
		w *= RETICLE_PEN
	if _glow:
		_draw_halo(ci, prims, w, col)
	var n: PackedFloat64Array = prims[1]
	var texts: PackedStringArray = prims[2]
	var i := 0
	var t := 0
	for k in prims[0] as PackedByteArray:
		match k:
			0:
				ci.draw_line(_pt(Vector2(n[i], n[i + 1])), _pt(Vector2(n[i + 2], n[i + 3])), col, w, true)
				i += 4
			1:
				ci.draw_arc(_pt(Vector2(n[i], n[i + 1])), n[i + 2] * _s, 0, TAU, 32, col, w, true)
				i += 3
			2:
				ci.draw_circle(_pt(Vector2(n[i], n[i + 1])), maxf(n[i + 2] * _s, w), col, true, -1.0, true)
				i += 3
			3:
				var a0: float = n[i + 3] - PI / 2.0
				ci.draw_arc(_pt(Vector2(n[i], n[i + 1])), n[i + 2] * _s, a0, a0 + n[i + 4], 24, col, w * 1.6, true)
				i += 5
			4:
				var at := Vector2(n[i], n[i + 1])
				var size: float = n[i + 3]
				var align := int(n[i + 2])
				if align == 1:
					at.x += 2.5 * size * texts[t].length()
				_gdi(ci, at, texts[t], align != 0, col, size)
				t += 1
				i += 4


## The halo under the Real HUD's lines, circles and arcs (hud_daylight; its texts get theirs in _gdi).
func _draw_halo(ci: CanvasItem, prims: Array, w: float, col: Color) -> void:
	var h := _halo(col)
	var hw := _halo_w(w)
	var n: PackedFloat64Array = prims[1]
	var i := 0
	for k in prims[0] as PackedByteArray:
		match k:
			0:
				ci.draw_line(_pt(Vector2(n[i], n[i + 1])), _pt(Vector2(n[i + 2], n[i + 3])), h, hw, true)
				i += 4
			1:
				ci.draw_arc(_pt(Vector2(n[i], n[i + 1])), n[i + 2] * _s, 0, TAU, 32, h, hw, true)
				i += 3
			2:
				i += 3
			3:
				var a0: float = n[i + 3] - PI / 2.0
				ci.draw_arc(
					_pt(Vector2(n[i], n[i + 1])), n[i + 2] * _s, a0, a0 + n[i + 4], 24, h, _halo_w(w * 1.6), true
				)
				i += 5
			4:
				i += 4


# --- traced values (original pixels; tests/godot/test_hud.gd) -----------------------------------------


## The DASH symbol (FUN_00539ac0) as polylines in original pixels from the helmet display's centre: the aircraft
## symbol's wings and tail (LineTo ∓4 → ∓1 leaves the last pixel: 4..2 px, as the marker; its circle
## Ellipse(−2, −2, 3, 3) is drawn by the caller) and,
## when `steady`, the attitude bar (−42, 2)→(−42, 0)→(−5, 0) and its mirror, rolled by the roll and moved down
## 1.5 px per degree of pitch (held at ±40°). Pitch / roll in degrees (roll right wing down +).
static func dash_symbol(pitch_deg: float, roll_deg: float, steady: bool) -> Array:
	var r := fposmod(roll_deg, 360.0)
	var p := fposmod(pitch_deg, 360.0)
	if p > 90.0 and p < 270.0:
		p = 180.0 - p
		r += 180.0
	elif p > 270.0:
		p -= 360.0
	p = clampf(p, -40.0, 40.0)
	var sn := sin(deg_to_rad(r))
	var cs := cos(deg_to_rad(r))
	var off := 1.5 * p
	var out := [[Vector2(-4, 0), Vector2(-2, 0)], [Vector2(4, 0), Vector2(2, 0)], [Vector2(0, -4), Vector2(0, -2)]]
	if steady:
		for side in [-1.0, 1.0]:
			var line := []
			for q in [Vector2(42 * side, 2), Vector2(42 * side, 0), Vector2(5 * side, 0)]:
				line.append(Vector2(float(int(cs * q.x + sn * q.y)), float(int(off + cs * q.y - sn * q.x))))
			out.append(line)
	return out


## The bar's blink (DAT_0065d7a4 / DAT_0083e550): beyond ±40° of pitch it flips every 300 ms of the frame
## clock (R+0x574); steady inside.
var _blink := 1
var _blink_ms := 0
var _blink_last := 0


func _dash_steady() -> bool:
	var now := Time.get_ticks_msec()
	var p := fposmod(float(cockpit.state.pitch), 360.0)
	if p > 90.0 and p < 270.0:
		p = 180.0 - p
	elif p > 270.0:
		p -= 360.0
	if absf(p) > 40.0:
		_blink_ms += now - _blink_last
		if _blink_ms > 300:
			_blink = -_blink
			_blink_ms = 0
	else:
		_blink = 1
	_blink_last = now
	return _blink == 1


## The heading tape (FUN_00537cd0, scale 1): 2 px per degree, ±57 px. `ticks`: x of the 5° ticks outside
## the box (|x| 11..57, 2 px up); `labels`: [x, "%02d" tens of degrees] every 10° (sprite font ending at
## x + 6, top 7 px above the line); `box`: "%03d" of the truncated heading; `caret`: the steering caret's x
## (bearing to the waypoint S+0x58 − heading, wrapped ±180°, 2 px/deg, clamped ±57).
static func heading_tape(heading_deg: float, bearing_deg: float) -> Dictionary:
	var h := fmod(heading_deg, 360.0)
	var box := posmod(int(heading_deg), 360)
	var ticks := []
	var off := int(-h * 2.0) % 10
	for i in range(-1, 11):
		var x := off - (i - 5) * 10
		if (x < -11 and x > -57) or (x > 11 and x < 57):
			ticks.append(x)
	var labels := []
	off = int(-h * 2.0) % 20
	var t := int(h * -0.1)
	for i in range(-1, 5):
		var x := off - (i - 2) * 20
		var v := (2 - t - i) * 10
		if v < 0:
			v += 360
		if (x < -11 and x > -57) or (x > 11 and x < 57):
			labels.append([x, "%02d" % ((v % 360) / 10)])
	var d := fposmod(bearing_deg, 360.0) - h
	if d > 180.0:
		d -= 360.0
	if d < -180.0:
		d += 360.0
	return {"ticks": ticks, "labels": labels, "box": "%03d" % box, "caret": clampi(int(2.0 * d), -57, 57)}


## printf "% 3d" (a blank for the sign, width 3).
static func _sp3(v: int) -> String:
	var t := ("" if v < 0 else " ") + str(v)
	return t.lpad(3)


## The HUD speed (FUN_005386c0 @538739, by the HUD mode S+0xfec through the table 0x538c78): NAV (0) the ground speed
## "% 3dG", the true speed "% 3dT" with the gear handle down (S+0x544); air-to-air (1 SRM, 2 MRM, 3 gun) and 9 the
## indicated airspeed "% 3d"; 4..8 the true speed "% 3dT"; above 9 nothing. [value kt, text]; [] for none.
static func speed_value(st: Dictionary, hud_mode: int, gear_down: bool) -> Array:
	var pick: Array
	if hud_mode == 0:
		pick = [st.tas_kt, "T"] if gear_down else [st.ground_kt, "G"]
	elif hud_mode <= 3 or hud_mode == 9:
		pick = [st.ias_kt, ""]
	elif hud_mode <= 8:
		pick = [st.tas_kt, "T"]
	else:
		return []
	var v := maxf(float(pick[0]), 0.0)
	return [v, _sp3(int(v)) + pick[1]]


static func speed_text(st: Dictionary, hud_mode: int, gear_down: bool) -> String:
	var v := speed_value(st, hud_mode, gear_down)
	return v[1] if v.size() > 0 else ""


## The speed scale (FUN_005386c0, scale 1): 0.6 px per kt (6 px ticks of 10 kt, 102 px tall, higher speeds up).
## `ticks`: [y, length] (3 px every 50 kt, else 4, drawn leftwards); `labels`: [y, "%d"] every 50 kt ≥ 0 outside
## the box (sprite font ending 3 px left of the line, top at y − 7); `caret`: the required-speed caret's offset
## up (clamp((required − V)·0.6, ±51), truncated), null in gun mode.
static func speed_scale(v: float, req) -> Dictionary:
	var ticks := []
	var major := int(v * 0.1) % 5
	major = major + 3 if major < 2 else major - 2
	var off := int(v * 0.6) % 6
	for i in 17:
		var y := (i - 8) * 6 + off
		if i == major:
			ticks.append([y, 3])
			major += 5
		else:
			ticks.append([y, 4])
	var labels := []
	off = int(v * 0.6) % 30 + 5
	var t := int(v * -0.02)
	for i in range(-1, 3):
		var y := off + 30 * (i - 1)
		var val := (1 - t - i) * 50
		if ((y < 0 and y > 5 - 51) or (y > 10 and y < 53)) and val >= 0:
			labels.append([y, str(val)])
	var caret = null
	if req != null:
		caret = int(clampf((float(req) - v) * 6.0 * 0.1, -51.0, 51.0))
	return {"ticks": ticks, "labels": labels, "caret": caret}


## The HUD altitude (FUN_005381c0): in NAV and HUD modes 4 / 5 with the gear handle up the radar altitude (S+0x3c, ft
## above the ground, ≥ 0) "%5d R", else the barometric altitude (S+8 m · 3.28084 when above 0) "%5d B".
## [value, text].
static func alt_value(st: Dictionary, hud_mode: int, gear_down: bool) -> Array:
	var a: float
	var tag := " B"
	if (hud_mode == 0 or hud_mode == 4 or hud_mode == 5) and not gear_down:
		a = maxf(float(st.get("agl_ft", 0.0)), 0.0)
		tag = " R"
	else:
		a = float(st.alt_ft)
		if a <= 0.0:
			a /= 3.28084
	return [a, "%5d" % int(a) + tag]


## The altitude scale (FUN_005381c0, scale 1): 20 ft per px (5 px ticks of 100 ft, 102 px tall). `ticks`:
## [y, length] (3 px every 500 ft, else 4, drawn rightwards); `labels`: [y, "%4.1f" thousands] every 500 ft
## outside the box (sprite font ending 25 px right of the line, top at y − 7).
static func alt_scale(a: float) -> Dictionary:
	var ticks := []
	var off := int(a / 20.0) % 5
	var major := int(a * 0.01) % 5
	for i in 20:
		var y := (i - 10) * 5 + off
		if i == major:
			ticks.append([y, 3])
			major += 5
		else:
			ticks.append([y, 4])
	var labels := []
	off = int(a / 20.0) % 25 + 5
	var t := int(a * 0.002)
	for i in range(-1, 4):
		var y := off + 25 * (i - 2)
		if (y < 0 and y > 5 - 51) or (y > 10 and y < 53):
			labels.append([y, "%4.1f" % (t * 0.5 - (i - 2) * 0.5)])
	return {"ticks": ticks, "labels": labels}


## The NAV cues of the waypoint object (FUN_00452e60 → FUN_004459f0): S+0x58 the bearing to the current
## waypoint (°, clockwise from north), S+0x5c its 2-D distance in NM, S+0x60 the minutes to it at the ground speed
## (1000 s when not moving), S+0x324 the speed (kt) that makes its time T (0 when T has passed).
static func nav_cues(st: Dictionary, route: Array, index: int) -> Dictionary:
	var out := {"bearing_deg": 0.0, "dist_nm": 0.0, "minutes": 1000.0 / 60.0, "req_kt": 0.0, "index": index}
	if route.is_empty():
		return out
	var w: Dictionary = route[clampi(index, 0, route.size() - 1)]
	var d: Vector2 = w.world - st.get("world", Vector2.ZERO)
	out.bearing_deg = 0.0 if d == Vector2.ZERO else rad_to_deg(atan2(d.x, d.y))
	var dist := d.length()
	out.dist_nm = dist * M_TO_NM
	var vh: float = float(st.get("ground_kt", 0.0)) / MS_TO_KT
	out.minutes = (dist / vh if vh != 0.0 else 1000.0) / 60.0
	var left: float = float(w.get("t", 0.0)) - float(st.get("time", 0.0))
	out.req_kt = dist / left * MS_TO_KT if left > 0.0 else 0.0
	# The ETA (state+0x318, FUN_00452e60): the time of day at arrival, at most 10 h ahead (0x600e40).
	out.eta = float(st.get("tod", st.get("time", 0.0))) + minf(out.minutes * 60.0, 36000.0)
	return out


## The text block (FUN_0052ef20): rows 0..2 left (left-aligned at the centre − TxtOffX), 3..5 right (ending at
## the centre + TxtOffX). 0: "AB %1d" with the afterburner lit (S+0x1054, the larger of two engines), else
## "T %03d" of the rpm (S+0x1040 ×100; the format's trailing '%' prints nothing); 1: "AP LVL" / "AP NAV"
## (autopilot S+0x1028 1 / 2) or the load factor "+%3.1fG" (≥ 0) / "%4.1fG"; 2: "NAV" in NAV, else "%1d %s %s"
## (selected store total, name, RDY / MAL); 3: "R %2.1f" (radar lock range, NM) with a lock; 4: in NAV and HUD
## modes 2 and 4..8 "W%02d  %02.1f" (waypoint number and NM), in modes 1 / 3 the lock's aspect "%2dL" / "%2dR";
## 5: in NAV "%3.1f MIN" below 60 minutes, in mode 5 the bomb time-to-go "%2d SEC" / "XX SEC" (≥ 90), in modes
## 1, 2, 8 "%2d SEC" and in mode 4 "%2d" of the last launched weapon's time left (S+0x380). Mode 1 without a lock
## shows "AUD" in row 4 while the cockpit has a target (S+0x3a4, `wp.target`: the seeker's; FUN_0052ef20 @52f437).
## Ours, a GPS bomb in modes 5 / 6: row 5 "IN RNG", row 3 the designated point's range.
## `v` rounded as the exe's `%.Nf` (MSVCRT: a tie away from zero, iaf_formats::crt); Godot's own `%` rounds through
## the platform's C library (glibc: a tie to even), so a value is passed through this before its `%.Nf`.
static func _crt(v: float, decimals: int) -> float:
	return ClassDB.class_call_static("IafCrt", "round", v, decimals)


static func text_block(
	st: Dictionary, mode: int, nav: Dictionary, wp: Dictionary, radar: Dictionary, twin: bool, flags: Array
) -> Array:
	var rows := ["", "", "", "", "", ""]
	var eng: PackedFloat32Array = st.get("engines", PackedFloat32Array([0, 0, 0, 0, 0, 0]))
	var dmg := func(i: int) -> bool: return i < flags.size() and bool(flags[i])
	var ab := int(st.get("afterburner", 0))
	var ab_l := 0 if dmg.call(8) or dmg.call(22) else ab
	var ab_r := 0 if dmg.call(9) or dmg.call(23) else ab
	var thr := absi(int(eng[0] * 100.0)) if eng.size() > 0 else 0
	if twin:
		ab_l = maxi(ab_l, ab_r)
		if eng.size() > 3:
			thr = maxi(thr, absi(int(eng[3] * 100.0)))
	rows[0] = "AB %1d" % ab_l if ab_l > 0 else "T %03d" % thr
	var ap := int(st.get("ap_mode", 0))
	var g := float(st.get("g", 1.0))
	var g1 := _crt(g, 1)
	rows[1] = "AP LVL" if ap == 1 else ("AP NAV" if ap == 2 else ("+%3.1fG" % g1 if g >= 0.0 else "%4.1fG" % g1))
	if mode == 0:
		rows[2] = "NAV"
	elif not wp.is_empty():
		rows[2] = (
			"%1d %s %s" % [int(wp.get("total", 0)), wp.get("name", ""), "RDY" if wp.get("ready", false) else "MAL"]
		)
	var lk: Dictionary = radar.get("lock", {})
	if not lk.is_empty():
		rows[3] = "R %2.1f" % _crt(float(lk.get("dist", 0.0)) * M_TO_NM, 1)
	var w_row := "W%02d  %02.1f" % [int(nav.index) + 1, _crt(float(nav.dist_nm), 1)]
	match mode:
		0:
			rows[4] = w_row
			if nav.minutes < 60.0:
				rows[5] = "%3.1f MIN" % _crt(nav.minutes, 1)
		1, 3:
			if not lk.is_empty():
				rows[4] = Mfd.aspect_text(float(lk.get("aspect", 0.0)))
			elif mode == 1 and wp.get("target", false):
				rows[4] = "AUD"
		2, 4, 6, 7, 8:
			rows[4] = w_row
		5:
			rows[4] = w_row
			# The bomb time-to-go with the impact off the HUD (S+0x620 = 1, S+0x638; weapons.md §9.4).
			var ag: Dictionary = wp.get("ag", {})
			if ag.get("off", false):
				var sec := int(float(ag.get("ttg", 0.0)))
				rows[5] = "XX SEC" if sec >= 90 else "%2d SEC" % sec
	# Ours: a GPS bomb (HUD modes 5 / 6): "IN RNG" inside its launch acceptability region, else the range to its
	# designated point "R %2.1f" (NM) when no radar lock fills row 3 (docs/weapons.md §13.3).
	var gps: Dictionary = wp.get("ag", {}).get("gps", {}) if mode in [5, 6] else {}
	if not gps.is_empty():
		rows[5] = "IN RNG" if gps.get("in_range", false) else ""
		if gps.get("designated", false) and lk.is_empty():
			rows[3] = "R %2.1f" % _crt(float(gps.get("dist", 0.0)) * M_TO_NM, 1)
	# Modes 1, 2, 8: "%2d SEC", mode 4: "%2d" of S+0x380, the last launched weapon's time left (FUN_00456520).
	if mode in [1, 2, 8]:
		rows[5] = "%2d SEC" % int(float(wp.get("sec", 0.0)))
	elif mode == 4:
		rows[5] = "%2d" % int(float(wp.get("sec", 0.0)))
	return rows


## The ILS lines (FUN_005309a0, scale 1) from the deviations (°, x localizer, y glideslope; S+0x1030 / 0x1034):
## the localizer's x = −trunc(−12·loc), the glideslope's y = −trunc(−12·gs) from the HUD centre, each held 1 px
## inside the field `f` (original pixels from the centre). Both lines are 32 px long, centred on the HUD centre's
## other coordinate, with 3 px end ticks. `whole` false (Modern IAF, Settings.hud_subpixel): the exact 12·deg, so
## the lines glide in place of 1/12° steps.
static func ils_lines(dev: Vector2, f: Rect2, whole := true) -> Vector2:
	var x := float(-int(-12.0 * dev.x)) if whole else 12.0 * dev.x
	var y := float(-int(-12.0 * dev.y)) if whole else 12.0 * dev.y
	return Vector2(clampf(x, f.position.x + 1, f.end.x - 1), clampf(y, f.position.y + 1, f.end.y - 1))


func _project(dir: Vector3) -> Vector2:
	# A direction in or behind the camera plane (the head turned 90° or more off it) has no projection
	# (unproject_position errors at the plane, mirrors behind it): far off-screen toward that side.
	var d := camera.global_basis.orthonormalized().inverse() * dir
	if d.z > -1e-3:
		var centre := (
			camera.unproject_position(camera.global_position - camera.global_basis.z * 1000.0) - global_position
		)
		var side := Vector2(d.x, -d.y)
		return centre + (side.normalized() if side.length() > 1e-6 else Vector2.DOWN) * size.length() * 4.0
	return camera.unproject_position(camera.global_position + dir * 1000.0) - global_position


## The gun cross in screen pixels: GunRetPositionY above the panel top, on the centre line. v1.0
## cockpit data (the value v1.0 shipped) gets v1.1's −10 px.
func gun_cross() -> Vector2:
	var h: Dictionary = cockpit.layout.get("HUD", {})
	var y: float = h.get("GunRetPositionY", h.get("BorePositionY", 135))
	if GUN_RET_V10.get(Settings.cockpit_folder(cockpit.cockpit_dir), -1.0) == y:
		y += GUN_RET_V11_SHIFT
	return Vector2(cockpit.size.x / 2, cockpit.view_y(cockpit.panel_top() - y * cockpit.ui_scale()))


## Flight path marker (HUD coordinates): the velocity vector projected through the camera (v1.1:
## pos + 200·dir perspective-projected into S+0x1c/0x20); null when behind the eye.
func _fpm_position() -> Variant:
	var dir: Vector3 = velocity_dir if velocity_dir != null else -camera.global_basis.z
	if camera.is_position_behind(camera.global_position + dir * 1000.0):
		return null
	return _project(dir)


## v1.1 pitch ladder (FUN_00538c90): the rung of the flight path angle γ passes through the marker,
## rung e sits (e − γ)·12 px above it along the rolled vertical; the 7 rungs from ⌊γ⌋₅ + 15° down to
## ⌊γ⌋₅ − 15°, a label on every 10° rung but the horizon.
func _draw_ladder(fpm: Vector2, st: Dictionary, s: float, w: float, font: Font, fs: int) -> void:
	var dir: Vector3 = velocity_dir if velocity_dir != null else -camera.global_basis.z
	var gamma := rad_to_deg(asin(clampf(dir.y, -1.0, 1.0)))
	var roll := deg_to_rad(-st.roll)
	var along := Vector2(cos(roll), sin(roll))
	for r in ladder_rungs(fpm, gamma, st.roll, s):
		_draw_rung(r[1], along, r[0], s, w, font, fs)


## The v1.1 ladder's rungs [[angle °, centre]] for the marker at `fpm`, flight path angle `gamma` and
## roll `roll_deg` (right wing down positive), at ui scale `s`.
static func ladder_rungs(fpm: Vector2, gamma: float, roll_deg: float, s: float) -> Array:
	var roll := deg_to_rad(-roll_deg)
	var up := Vector2(sin(roll), -cos(roll))
	var top := int(floor(gamma / 5.0)) * 5 + 15
	var out := []
	for k in LADDER_RUNGS:
		var e := top - 5 * k
		if absi(e) <= 90:
			out.append([e, fpm + up * (e - gamma) * LADDER_PX_PER_DEG * s])
	return out


## Our conformal ladder: rungs every 5° projected through the camera, rotated with the horizon.
func _draw_conformal_ladder(st: Dictionary, s: float, w: float, font: Font, fs: int) -> void:
	var screen_roll := deg_to_rad(-st.roll)
	var along := Vector2(cos(screen_roll), sin(screen_roll))
	for r in conformal_rungs(st.heading):
		if r[1].y >= -20 * s and r[1].y <= size.y + 20 * s:
			_draw_rung(r[1], along, r[0], s, w, font, fs)


## The conformal ladder's rungs [[angle °, centre]]: each angle at heading `heading_deg` through the camera.
func conformal_rungs(heading_deg: float) -> Array:
	var yaw := deg_to_rad(-heading_deg)
	var out := []
	for e in range(-90, 91, 5):
		var el := deg_to_rad(e)
		var dir := Vector3(0, sin(el), -cos(el)).rotated(Vector3.UP, yaw)
		if not camera.is_position_behind(camera.global_position + dir * 1000.0):
			out.append([e, _project(dir)])
	return out


## One rung at `c` (FUN_00538c90, P(u, r) = u along the rung, r down the rolled vertical): above the horizon
## solid from 9 to 32 px each side with 3 px end ticks toward the horizon; the horizon from 9 to 46 px; below
## dashed (9–20, 22–25, 27–32 px) with the end ticks up; "%02d" of the angle on every 10° rung but the horizon,
## in the sprite font ending at P(±39, 0) + (5, −2), shown when that point is inside the field.
func _draw_rung(c: Vector2, along: Vector2, e: int, s: float, w: float, _font: Font, _fs: int) -> void:
	var down := Vector2(-along.y, along.x)
	var col: Color = _hc()
	var at := func(u: float, r: float) -> Vector2: return c + (along * u + down * r) * s
	for side in [1.0, -1.0]:
		if e == 0:
			draw_line(at.call(9 * side, 0), at.call(46 * side, 0), col, w)
		elif e > 0:
			draw_polyline(
				PackedVector2Array([at.call(9 * side, 0), at.call(32 * side, 0), at.call(32 * side, 3)]), col, w
			)
		else:
			draw_line(at.call(9 * side, 0), at.call(20 * side, 0), col, w)
			draw_line(at.call(22 * side, 0), at.call(25 * side, 0), col, w)
			draw_polyline(
				PackedVector2Array([at.call(27 * side, 0), at.call(32 * side, 0), at.call(32 * side, -3)]), col, w
			)
		if e != 0 and e % 10 == 0:
			var p: Vector2 = (at.call(39 * side, 0) - _c) / s + Vector2(5, -2)
			if _field().has_point(p):
				_ladder_labels.append([p, "%02d" % absi(e)])


## The marker (FUN_00538c90): Ellipse(x−2, y−2, x+3, y+3) (outline pixels 2 px from the centre), wings from
## 4 to 1 px either side and a tail from 4 to 1 px up (LineTo leaves the last pixel: 4..2 px drawn).
func _draw_fpm(p: Vector2, s: float, w: float) -> void:
	draw_arc(p, 2.0 * s, 0, TAU, 16, _hc(), w)
	draw_line(p + Vector2(2, 0) * s, p + Vector2(4, 0) * s, _hc(), w)
	draw_line(p - Vector2(2, 0) * s, p - Vector2(4, 0) * s, _hc(), w)
	draw_line(p - Vector2(0, 2) * s, p - Vector2(0, 4) * s, _hc(), w)


# --- weapon symbology (docs/weapons.md §6; FUN_0052ef20, FUN_0052fa10, FUN_0052ffb0) ----------------

## The gun pipper sprite: mfds.bmp (132,792)–(164,824), colour key 0xffff00 (FUN_00530040).
var _pipper: Texture2D


func _pipper_tex() -> Texture2D:
	if _pipper == null and cockpit.tex.has("MFDS"):
		var img: Image = cockpit.tex.MFDS.get_image()
		if img != null:
			if img.is_compressed():
				img.decompress()
			var a: float = cockpit.layout.get("image_scale", 1)
			var r := img.get_region(Rect2i(Vector2i(132, 792) * a, Vector2i(32, 32) * a))
			r.convert(Image.FORMAT_RGBA8)
			for y in r.get_height():
				for x in r.get_width():
					var c := r.get_pixel(x, y)
					if c.r > 0.9 and c.g > 0.9 and c.b < 0.1:
						r.set_pixel(x, y, Color(0, 0, 0, 0))
			_pipper = ImageTexture.create_from_image(r)
	return _pipper


func _draw_weapons(s: float, w: float, gun: Vector2, dash := false) -> void:
	var wp: Dictionary = cockpit.weapons
	if wp.is_empty():
		return
	var col: Color = _hc()
	var mode := int(wp.hud_mode)
	if dash and mode >= 3 and mode <= 6:
		return  # FUN_00530040 / FUN_005302d0 test R+0x2788
	match mode:
		1, 2:
			# SRM / MRM (FUN_0052ffb0 / FUN_0052ff30 → FUN_00537120): the missile circle r = size · 12 px (at least
			# 10, at most the field's right / bottom extent from the HUD centre) on the HUD centre; with a radar lock
			# a caret outside it at the locked target's bearing (state+0x4c; tip on the circle, 4 px deep, 4 px wide,
			# at angle bearing + π from up, clockwise: UNCERTAIN sign of FUN_0044e770).
			# The break X (S+0x1024) hides both.
			var r := minf(maxf(float(wp.circle) * 12.0, 10.0) * s, minf(size.x - _c.x, size.y - _c.y))
			var no_x: bool = not wp.get("break_x", false)
			if no_x:
				draw_arc(_c, r, 0, TAU, 48, col, w)
			if no_x and wp.get("bearing") != null:
				var a: float = float(wp.bearing) + PI
				var dir := Vector2(sin(a), -cos(a))
				var perp := Vector2(cos(a), sin(a))
				var base := _c + dir * (r + 4.0 * s)
				draw_polyline(
					PackedVector2Array([_c + dir * r, base + perp * 2.0 * s, base - perp * 2.0 * s, _c + dir * r]),
					col,
					w
				)
			if mode == 1 and wp.have_missiles:
				# The seeker diamond ±7 px, held inside the field along the line from the centre (FUN_0052db30).
				var d: Vector2 = _pt(waypoint_marker_point(wp.seeker, _field()))
				var k := 7.0 * s
				draw_polyline(
					PackedVector2Array(
						[
							d + Vector2(0, -k),
							d + Vector2(k, 0),
							d + Vector2(0, k),
							d + Vector2(-k, 0),
							d + Vector2(0, -k)
						]
					),
					col,
					w
				)
			if mode == 2 and wp.get("mrm_point") != null:
				_draw_mrm_point(wp.mrm_point, s, w, col)
		7, 8:
			# HARM (FUN_0052fef0) / TV (FUN_0052fa10 case 7): the seeker diamond (FUN_00536ff0, ±7 px) on the selected
			# emitter's / the EO centre point's projection, held inside the field along the line from the HUD centre.
			var hp = wp.get("harm_point" if mode == 8 else "tv_point")
			if hp != null and camera != null and host_world_to_scene.is_valid():
				var sp: Vector3 = host_world_to_scene.call(hp)
				if not camera.is_position_behind(sp):
					var d := clip_toward(_c, camera.unproject_position(sp) - global_position)
					var k := 7.0 * s
					draw_polyline(
						PackedVector2Array(
							[
								d + Vector2(0, -k),
								d + Vector2(k, 0),
								d + Vector2(0, k),
								d + Vector2(-k, 0),
								d + Vector2(0, -k)
							]
						),
						col,
						w
					)
		3, 4:
			var pip = wp.pipper
			var p = null
			if int(wp.hud_mode) == 3 and pip != null:
				p = gun + Vector2(float(int(pip.x)), float(int(pip.y))) * s
			elif pip != null and camera != null and host_world_to_scene.is_valid():
				var sp: Vector3 = host_world_to_scene.call(pip)
				if not camera.is_position_behind(sp):
					p = camera.unproject_position(sp) - global_position
			if p != null:
				var lk: Dictionary = cockpit.radar.get("lock", {})
				_pipper_at = {
					"p": pipper_clamp(p, Rect2(Vector2.ZERO, size), s),
					"arc": range_arc(float(lk.dist)) if not lk.is_empty() else 0.0
				}
		5, 6:
			var gps: Dictionary = wp.get("ag", {}).get("gps", {})
			if gps.get("designated", false):
				_draw_gps(gps, s, w, col)
			else:
				_draw_ag(wp.get("ag", {}), s, w, col)


## Ours (a GPS bomb at a designated point, docs/weapons.md §13.3): the aim's diamond (±7 px, as the TV / HARM one),
## held inside the HUD along the line from the HUD centre, and a line from the flight path marker to it: the steering
## to the point. In the launch acceptability region the diamond carries a centre dot.
func _draw_gps(gps: Dictionary, s: float, w: float, col: Color) -> void:
	if camera == null or not host_world_to_scene.is_valid():
		return
	var sp: Vector3 = host_world_to_scene.call(gps.aim)
	var d: Vector2
	if camera.is_position_behind(sp):
		var b := camera.global_basis.inverse() * (sp - camera.global_position)
		d = clip_toward(_c, _c + Vector2(b.x, -b.y).normalized() * size.length())
	else:
		d = clip_toward(_c, camera.unproject_position(sp) - global_position)
	var k := 7.0 * s
	draw_polyline(
		PackedVector2Array(
			[d + Vector2(0, -k), d + Vector2(k, 0), d + Vector2(0, k), d + Vector2(-k, 0), d + Vector2(0, -k)]
		),
		col,
		w
	)
	var a := _ag_anchor()
	if a.distance_to(d) > k:
		draw_line(a, d + (a - d).normalized() * k, col, w)
	if gps.get("in_range", false):
		draw_circle(d, maxf(1.5 * s, w), col)


## The gun pipper (FUN_00530040, HUD modes 3 / 4) on `outer`: the 32×32 sprite and, with a radar lock, the range arc
## (pen 2 px, r 11 px about the pipper centre) from 12 o'clock clockwise by `arc`.
func _draw_pipper(p: Vector2, arc: float, w: float) -> void:
	var col: Color = _hc()
	var t := _pipper_tex()
	if t != null:
		outer.draw_texture_rect(t, Rect2(p - Vector2(16, 16) * _s, Vector2(32, 32) * _s), false)
	else:
		outer.draw_arc(p, 8 * _s, 0, TAU, 24, col, w)
	if arc > 0.0:
		outer.draw_arc(p, 11.0 * _s, -PI / 2.0, -PI / 2.0 + arc, 32, col, 2.0 * w)


## FUN_00530040: the pipper's centre is held inside the field `f` (HUD px): x in [left, right], y in
## [top, bottom − 2] (the sprite's corner clamped to −16 / −16 / −16 / −18).
static func pipper_clamp(p: Vector2, f: Rect2, s: float) -> Vector2:
	return Vector2(clampf(p.x, f.position.x, f.end.x), clampf(p.y, f.position.y, f.end.y - 2.0 * s))


## FUN_00530040's range arc: the lock range (S+0x388, NM = m × 0.00053937, at least 0) → r·0.5·2π rad; none (0) from
## 1.95 NM up or at most 0.05236 rad (3°).
static func range_arc(dist_m: float) -> float:
	var nm := maxf(dist_m * 0.00053937, 0.0)
	if nm >= 1.95:
		return 0.0
	var a := nm * 0.5 * TAU
	return a if a > 0.05235987715423107 else 0.0


## The MRM's predicted target point (FUN_00536ea0, state+0xe74): a 5×5 blob of lines; clipped to the HUD
## rectangle it blinks (300 ms phases).
func _draw_mrm_point(p_world: Vector3, s: float, w: float, col: Color) -> void:
	if camera == null or not host_world_to_scene.is_valid():
		return
	var sp: Vector3 = host_world_to_scene.call(p_world)
	if camera.is_position_behind(sp):
		return
	var p := camera.unproject_position(sp) - global_position
	var r := Rect2(Vector2.ZERO, size)
	var q := Vector2(clampf(p.x, r.position.x, r.end.x), clampf(p.y, r.position.y, r.end.y))
	if q != p and (Time.get_ticks_msec() / 300) % 2 == 1:
		return
	for row in [[-1, 1, -2], [-2, 2, -1], [-2, 2, 0], [-2, 2, 1], [-1, 2, 2]]:
		draw_line(q + Vector2(row[0], row[2]) * s, q + Vector2(row[1], row[2]) * s, col, w)


## The mode-5 symbols (FUN_005302d0; px of the 640x480 HUD × s). P = the pipper's projection clipped
## to the HUD edge along the line from the flight path marker A (itself held inside the HUD). The
## symbols blink (300 ms phases) for 1 s after the last bomb.
## - CCIP (on the HUD): the fall line from the circle's edge (9 px) to A, a circle r 8, a centre dot.
## - Delayed (off the HUD): the same, plus a 20 px cue bar across the line that moves from A to P as
##   the time-to-go runs from 10 to 0 s.
## - Delayed, frozen (Space held): the circle at the frozen target, a steering line 400 px up the
##   rolled vertical, and the release cue bar on it 100·min(0.1·ttg, 1) px above the marker's level.
func _draw_ag(ag: Dictionary, s: float, w: float, col: Color) -> void:
	if ag.is_empty() or ag.get("pipper") == null or camera == null or not host_world_to_scene.is_valid():
		return
	if ag.get("blink", false) and (Time.get_ticks_msec() / 300) % 2 == 1:
		return
	var sp: Vector3 = host_world_to_scene.call(ag.pipper)
	if camera.is_position_behind(sp):
		return
	var a := _ag_anchor()
	var p := clip_toward(a, camera.unproject_position(sp) - global_position)
	var d := p - a
	var len := d.length()
	var u := d / len if len > 0.0 else Vector2(0, 1)
	if ag.get("off", false) and ag.get("frozen", false):
		var roll := deg_to_rad(float(cockpit.state.roll))
		var down := Vector2(sin(roll), cos(roll))
		var perp := Vector2(-down.y, down.x)
		draw_arc(p, 8 * s, 0, TAU, 24, col, w)
		draw_line(p - down * 9 * s, p - down * 400 * s, col, w)
		var k := clampf(0.1 * float(ag.ttg), 0.0, 1.0)
		var l := d.dot(down) + 100.0 * k * s
		var q := p - down * l
		draw_line(q + perp * 10 * s, q - perp * 10 * s, col, w)
		draw_rect(Rect2(p, Vector2(1, 1) * maxf(_dot, s)), col)
		return
	if ag.get("off", false):
		var n := len * clampf((10.0 - float(ag.ttg)) * 0.1, 0.0, 1.0)
		var perp := Vector2(-u.y, u.x)
		draw_line(a + u * n + perp * 10 * s, a + u * n - perp * 10 * s, col, w)
	if len > 9 * s:
		draw_line(p - u * 9 * s, a, col, w)
	draw_arc(p, 8 * s, 0, TAU, 24, col, w)
	draw_rect(Rect2(p, Vector2(1, 1) * maxf(_dot, s)), col)


## The flight path marker held inside the HUD (R+0x2780 / 0x2784), else the HUD centre.
func _ag_anchor() -> Vector2:
	var f = _fpm_position() if camera != null else null
	if f == null:
		return size / 2
	return Vector2(clampf(f.x, 0.0, size.x), clampf(f.y, 0.0, size.y))


## A point clipped to the HUD rectangle along the line from `a` (inside) (FUN_0052db30).
func clip_toward(a: Vector2, p: Vector2) -> Vector2:
	var r := Rect2(Vector2.ZERO, size)
	if r.has_point(p):
		return p
	var d := p - a
	var k := 1.0
	if d.x > 0.0:
		k = minf(k, (r.end.x - a.x) / d.x)
	elif d.x < 0.0:
		k = minf(k, (r.position.x - a.x) / d.x)
	if d.y > 0.0:
		k = minf(k, (r.end.y - a.y) / d.y)
	elif d.y < 0.0:
		k = minf(k, (r.position.y - a.y) / d.y)
	return a + d * maxf(k, 0.0)


## The mode-5 HUD test (FUN_0045d1d0 → FUN_004dc6d0, cockpit views only): {off} for a world point on
## the HUD; off it, the scene ray through the point clipped to the HUD edge (the renderer's ground
## query FUN_00401fc0 then finds the target under it).
func ccip_clip(world: Vector3) -> Dictionary:
	if camera == null or not is_visible_in_tree() or not host_world_to_scene.is_valid():
		return {"off": false}
	var sp: Vector3 = host_world_to_scene.call(world)
	var p: Vector2
	if camera.is_position_behind(sp):
		p = size / 2 + Vector2(0, size.y)
	else:
		p = camera.unproject_position(sp) - global_position
	if Rect2(Vector2.ZERO, size).has_point(p):
		return {"off": false}
	var c := clip_toward(_ag_anchor(), p) + global_position
	return {"off": true, "origin": camera.project_ray_origin(c), "dir": ray_normal(camera, c)}


## The camera's ray direction (scene, normalized) through viewport point `p`. Camera3D.project_ray_normal and
## project_position ignore the frustum offset of the cockpit camera (PROJECTION_FRUSTUM), so the ray comes from
## the inverse of the camera's projection matrix itself (the inverse of unproject_position).
static func ray_normal(cam: Camera3D, p: Vector2) -> Vector3:
	var vs := cam.get_viewport().get_visible_rect().size
	var ndc := Vector4(p.x / vs.x * 2.0 - 1.0, 1.0 - p.y / vs.y * 2.0, 0.5, 1.0)
	var q: Vector4 = cam.get_camera_projection().inverse() * ndc
	var local := Vector3(q.x, q.y, q.z) / q.w
	return (cam.global_basis.orthonormalized() * local).normalized()


## The target designator box (FUN_00537330): drawn with a radar lock or a designated point (S+0xa20 / S+0xa1c,
## FUN_0052f690), 15 px (10 px in GMT / MAP) at the projection of the target point S+0xff4 (FUN_0045a810 →
## FUN_0044e370: the locked unit, else the designated point radar+0x58..0x60 = ctl+0xdc), held at the HUD edge
## with a line from the HUD centre when outside; an X inside for a friendly unit.
func _draw_target_box(s: float, w: float) -> void:
	var b := target_box(s)
	if b.is_empty():
		return
	var col: Color = _hc()
	var p: Vector2 = b.p
	var h: float = b.h
	if b.edge:
		draw_line(size / 2, p, col, w)
	draw_rect(Rect2(p - Vector2(h, h), Vector2(2 * h, 2 * h)), col, false, w)
	if not b.hostile:
		draw_line(p - Vector2(h, h), p + Vector2(h, h), col, w)
		draw_line(p + Vector2(-h, h), p + Vector2(h, -h), col, w)
	# The shoot cue (state+0x1010 in HUD modes 1 / 2): a triangle under the box, apex 2h − 6 px below its centre,
	# base 2h below, ±3 px.
	if bool(cockpit.weapons.get("shoot", false)) and _mode() in [1, 2]:
		var l := 2.0 * h
		var a := p + Vector2(0, l - 6.0 * _s)
		draw_polyline(
			PackedVector2Array([a, p + Vector2(3, 0) * _s + Vector2(0, l), p + Vector2(-3, 0) * _s + Vector2(0, l), a]),
			col,
			w
		)


## The F-15I's APG-70 cue for HUD window 14: SNIFF, FLOOD or "".
static func _apg70_cue(rd: Dictionary) -> String:
	var a: Dictionary = rd.get("real", {}).get("apg70", {})
	return "SNIFF" if a.get("sniff", false) else ("FLOOD" if a.get("flood", false) else "")


## The F-15I's VI mode with a lock: the target's speed (m/s), null otherwise.
static func _vi_speed(rd: Dictionary):
	var lk: Dictionary = rd.get("lock", {})
	if not rd.get("real", {}).get("apg70", {}).get("vi", false) or lk.is_empty():
		return null
	return float(lk.get("speed", 0.0)) / MS_TO_KT


## The F-15I's HUD CG (TO p. 1-63): the command ground speed (kt) while the UFC's DATA 2 selects CG, null otherwise.
func _f15_cg():
	if cockpit.ufc == null or not cockpit.ufc_state.get("f15_cg", false):
		return null
	var kt: int = cockpit.ufc.cg(cockpit.ufc_nav())
	return float(kt) if kt >= 0 else null


## The layout's own fit of the F-15A/C HUD's scales to its glass (the Baz's [HUD] Inset, ScalesY, ScalesHalf and RowsY;
## crates/iaf-avionics real_hud/mod.rs Fit); null: the display's own places.
func _scales_fit() -> Variant:
	var h: Dictionary = cockpit.layout.get("HUD", {})
	return {"inset": h.Inset, "y": h.ScalesY, "half": h.ScalesHalf, "rows": h.RowsY} if h.has("ScalesY") else null


## The real FCR's AGR slant range (m), null without one (radar.rs ground_controls).
static func _agr_m(rd: Dictionary):
	var m := float(rd.get("real", {}).get("ag", {}).get("agr", -1.0))
	return m if m >= 0.0 else null


## The box: {p (HUD px), h (half size), edge (held at the HUD edge), hostile}; {} without a lock or a designation.
func target_box(s: float) -> Dictionary:
	var r: Dictionary = cockpit.radar
	var lk: Dictionary = r.get("lock", {})
	if (lk.is_empty() and not r.get("designated", false)) or camera == null or not host_world_to_scene.is_valid():
		return {}
	var sp: Vector3 = host_world_to_scene.call(lk.pos if not lk.is_empty() else r.desig)
	var centre := size / 2
	var p: Vector2
	if camera.is_position_behind(sp):
		var d := camera.global_basis.inverse() * (sp - camera.global_position)
		p = centre + Vector2(d.x, -d.y).normalized() * size.length()
	else:
		p = camera.unproject_position(sp) - global_position
	var h := (5.0 if int(r.get("mode", 0)) >= 7 else 7.5) * s
	var inner := Rect2(Vector2(h, h), size - Vector2(2 * h, 2 * h))
	var edge := not inner.has_point(p)
	if edge:
		var d := p - centre
		var k := minf(
			absf((inner.size.x / 2) / d.x) if d.x != 0.0 else INF, absf((inner.size.y / 2) / d.y) if d.y != 0.0 else INF
		)
		p = centre + d * k
	return {"p": p, "h": h, "edge": edge, "hostile": bool(lk.get("hostile", true))}


## World point -> the camera's global frame (set by the flight scene: terrain_view.gd world_to_global).
var host_world_to_scene: Callable


## The waypoint marker (FUN_00537b30, S+0x102c: NAV and HUD modes 4..8, FUN_00450460): the current waypoint
## on the ground (S+0x70 at the terrain height, projected into S+0x328) as a 10 px circle, held on the field's
## edge along the line from the HUD centre (FUN_0052db30), labelled "%d" (its number) or "T" for a target
## waypoint (action 5) in Arial at (+6, +6).
func _draw_waypoint_marker(w: float) -> void:
	var m := _mode()
	if (
		not (m == 0 or (m >= 4 and m <= 8))
		or cockpit.waypoints.is_empty()
		or camera == null
		or not host_world_to_scene.is_valid()
	):
		return
	var i := clampi(cockpit.current_waypoint, 0, cockpit.waypoints.size() - 1)
	var wpt: Dictionary = cockpit.nav_waypoints()[i]
	var z := 0.0
	if host_ground.is_valid():
		var g = host_ground.call(wpt.world.x, wpt.world.y)
		z = float(g) if g != null else 0.0
	var sp: Vector3 = host_world_to_scene.call(Vector3(wpt.world.x, wpt.world.y, z))
	var p: Vector2
	if camera.is_position_behind(sp):
		var d := camera.global_basis.inverse() * (sp - camera.global_position)
		p = Vector2(d.x, -d.y).normalized() * 10000.0
	else:
		p = (camera.unproject_position(sp) - global_position - _c) / _s
	p = waypoint_marker_point(p, _field())
	var c := _pt(p)
	draw_arc(c, 4.5 * _s, 0, TAU, 24, _hc(), w)
	_gdi(self, p + Vector2(6, 6), "T" if int(wpt.get("action", 0)) == 5 else str(i + 1))


## FUN_0052db30: a point outside the field `f` moves along the line from the HUD centre to the field's edge.
static func waypoint_marker_point(p: Vector2, f: Rect2) -> Vector2:
	if f.has_point(p) or p == Vector2.ZERO:
		return p
	var k := 1.0
	if p.x < f.position.x:
		k = minf(k, f.position.x / p.x)
	if p.x > f.end.x:
		k = minf(k, f.end.x / p.x)
	if p.y < f.position.y:
		k = minf(k, f.position.y / p.y)
	if p.y > f.end.y:
		k = minf(k, f.end.y / p.y)
	return p * k
