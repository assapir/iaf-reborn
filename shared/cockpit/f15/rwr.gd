# Ours (docs/real-mfd.md "TEWS display", modern-iaf/docs/research/f15baz.md §11.2): the F-15C Baz's round warning
# scope, green on black: an outer ring of 12 ticks, an inner ring and a cross at the jet. Each radar is its code at
# its bearing, the stronger the nearer the middle (ews.rs Twd); an aircraft's carries a hat, a new one a half circle
# over it, the first in priority a diamond, a launch a flashing circle. An open X in the middle is the jammer:
# flashing on standby, steady while it works. The jet has no missile approach warner, so none is drawn.
extends RefCounted

const C := Vector2(66.0, 66.0)
## The outer ring (MFD px): clear of the round glass's edge, 65 px from the middle.
const R := 60.0
const SIZE := 7.5
## The symbols' share of the ring: a code on the search ring (0.9) with its marks stays inside the glass.
const K := 0.86


func draw(d) -> void:
	var ink: Color = d.ink()
	for k in 12:
		var u := Vector2.from_angle(TAU * k / 12.0)
		d.line(C + u * R, C + u * (R - (6.0 if k % 3 == 0 else 3.5)), ink, d.LINE)
	d.circle(C, R, ink, d.THIN)
	d.circle(C, R * 0.42, ink, d.THIN)
	d.line(C - Vector2(3.0, 0.0), C + Vector2(3.0, 0.0), ink, d.LINE)
	d.line(C - Vector2(0.0, 3.0), C + Vector2(0.0, 3.0), ink, d.LINE)
	var blink := int(Time.get_ticks_msec() / 300) % 2 == 0
	var w: Dictionary = d.cockpit.weapons
	if bool(w.get("jammer", false)) and (bool(d.cockpit.indicators[6]) or blink):
		for s in [Vector2(1, 1), Vector2(1, -1), Vector2(-1, 1), Vector2(-1, -1)]:
			d.line(C + s * 5.0, C + s * 10.0, ink, d.LINE)
	var labels := []
	for y in d.cockpit.ews.get("symbols", []):
		var p: Vector2 = C + Vector2(y.at.x, -y.at.y) * R * K
		var t := String(y.label)
		labels.append(t)
		d.text(p + Vector2(-d.text_width(t, SIZE) / 2.0, SIZE * 0.36), t, SIZE, ink)
		if y.kind == "air":
			d.poly(PackedVector2Array([p + Vector2(-3, -3.4), p + Vector2(0, -5.6), p + Vector2(3, -3.4)]), ink, d.THIN)
		if y.new:
			d.poly(
				PackedVector2Array(range(9).map(func(i): return p + Vector2.from_angle(PI + PI * i / 8.0) * 7.0)),
				ink,
				d.LINE
			)
		if y.launch and blink:
			d.circle(p, 7.0, ink, d.LINE)
		if y.diamond:
			var q := [Vector2(0, -8), Vector2(8, 0), Vector2(0, 8), Vector2(-8, 0)]
			d.poly(PackedVector2Array(q.map(func(o): return p + o)), ink, d.THIN, true)
	d.shown.rwr = {"labels": labels}
