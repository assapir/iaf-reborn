# Ours (docs/f15i.md §4.2): the F-15I's HUD format on the display frame (f15_mpd.gd), 132 x 132 MFD px: the HUD
# repeater (TO 1F-15E-1 p. 1-133 lists it with the recordable formats): the Real HUD's symbols of this frame (hud.gd
# real_hud, IafRealHud) drawn in the display's ink, the HUD's field fitted to the glass's width. The repeater's own
# layout is in TO 1F-15E-34 (not public): the symbols without the outside picture are inferred. RCD on PB13 is the
# frame's.
extends RefCounted

## The HUD's field across this much of the glass (MFD px).
const WIDTH := 120.0
## Original HUD pixels a text em (hud.gd _gdi_size: 10 / 1.15).
const EM := 8.7


func draw(d) -> void:
	var ink: Color = d.ink()
	var hud = d.cockpit.hud
	var r: Dictionary = hud.real_hud() if hud != null else {}
	if r.is_empty():
		d.text(Vector2(66.0 - d.text_width("NO HUD", 6.0) / 2.0, 66.0), "NO HUD", 6.0, ink)
		d.shown.hud = {"prims": 0}
		return
	if d.cockpit.cc_failed:  # the back-up mode's format is the HUD's alone, no repeater (TO p. 1-82)
		d.text(Vector2(66.0 - d.text_width("STBY", 6.0) / 2.0, 66.0), "STBY", 6.0, ink)
		d.shown.hud = {"prims": 0, "stby": true}
		return
	var f: Rect2 = hud.field()
	var s := WIDTH / f.size.x
	var c := Vector2(66.0, 66.0) - f.get_center() * s
	var n := 0
	for layer in [r.field, r.outer]:
		n += _prims(d, layer, c, s, ink)
	d.shown.hud = {"prims": n}


## One packed layer (IafRealHud.frame_packed: kinds, numbers, texts) at centre `c`, scale `s`; the count drawn.
func _prims(d, prims: Array, c: Vector2, s: float, ink: Color) -> int:
	var v: PackedFloat64Array = prims[1]
	var texts: PackedStringArray = prims[2]
	var i := 0
	var t := 0
	var p := func(k: int) -> Vector2: return c + Vector2(v[k], v[k + 1]) * s
	for k in prims[0] as PackedByteArray:
		match k:
			0:
				d.line(p.call(i), p.call(i + 2), ink, d.THIN)
				i += 4
			1:
				d.circle(p.call(i), v[i + 2] * s, ink, d.THIN)
				i += 3
			2:
				d.circle(p.call(i), maxf(v[i + 2] * s, 0.4), ink, d.THIN)
				i += 3
			3:
				var a0: float = v[i + 3] - PI / 2.0
				var pts := PackedVector2Array()
				for j in 9:
					var a := a0 + v[i + 4] * j / 8.0
					pts.append(p.call(i) + Vector2(cos(a), sin(a)) * v[i + 2] * s)
				d.poly(pts, ink, d.THIN)
				i += 5
			4:
				var size: float = EM * v[i + 3] * s
				var at: Vector2 = p.call(i)
				# 0 from the left, 1 centred, 2 to the right (hud.gd _draw_prims)
				at.x -= d.text_width(texts[t], size) * [0.0, 0.5, 1.0][clampi(int(v[i + 2]), 0, 2)]
				d.text(at, texts[t], size, ink)
				t += 1
				i += 4
	return prims[0].size()
