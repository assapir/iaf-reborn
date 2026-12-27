# IafStrokes against Godot's own antialiased draws (crates/iaf-avionics/src/strokes.rs): random lines, polylines, arcs,
# circles and clipped tracks drawn by both into two viewports, which must hold the same picture, byte for byte. Two
# exceptions, too small to see: all kinds mixed, 1 level of 255 at a few pixels; the clipped ones 2 levels, where a
# track crosses itself (Godot's clip gives the runs in another order and direction; its own runs drawn as strokes are
# the same). A real render (the headless renderer draws nothing), so not in tools/test.sh:
#   flock ~/.cache/iaf-gpu-bench.lock tools/godot_window.sh IAF_DEFAULT_SETTINGS=1 -- --path modern-iaf \
#     -s ../tests/godot/_strokes_shot.gd --log-file <temp> [-- --save DIR]
extends "res://../tests/godot/base.gd"

const SIZE := 512
const KINDS := 10
const ROUNDS := 20
const RECT := Rect2(60, 80, 330, 300)


## Draws the round's shapes: `mode` 0 with Godot's calls, 1 with IafStrokes, 2 the same with Godot's own line clip.
class Pad:
	extends Node2D
	var mode := 0
	var round_no := 0
	var strokes := IafStrokes.new()

	func _draw() -> void:
		var r := RandomNumberGenerator.new()
		r.seed = round_no
		var k := 0.35 + 0.4 * (round_no % 7)  # the canvases' scales
		draw_set_transform(Vector2(3.3, 1.7), 0.0, Vector2(k, k))
		var at := func() -> Vector2: return Vector2(r.randf(), r.randf()) * SIZE / k
		for i in 60:
			var col := Color(r.randf(), r.randf(), r.randf(), 1.0 if i % 3 else 0.6)
			var w := r.randf_range(0.4, 6.0)
			var pts := PackedVector2Array()
			for n in r.randi_range(2, 20):
				pts.append(at.call())
			match i % 7 if round_no % KINDS == 0 else round_no % KINDS - 1:  # all kinds but the cut ones, then each alone
				0:
					_line(at.call(), at.call(), col, w)
				1:
					if i % 2:
						pts.append(pts[0])  # closed
					_poly(pts, col, w)
				2:
					_arc(
						at.call(), r.randf_range(2, 150), r.randf() * TAU, r.randf() * TAU, r.randi_range(3, 64), col, w
					)
				3:
					_arc(at.call(), r.randf_range(2, 150), 0.0, TAU, 48, col, w)
				4:
					var p: Vector2 = at.call()
					_poly(PackedVector2Array([p, p + Vector2(r.randf_range(1, 40), 0)]), col, w)
				5:
					_dot(at.call(), r.randf_range(0.5, 9.0), col)
				6:
					_dashed(at.call(), r.randf_range(5, 150), col, w)
				7:
					_clipped(pts, col, w)
				8:
					_ring(at.call(), r.randf_range(20, 250), col, w)
		if mode > 0:
			strokes.flush(get_canvas_item())

	func _line(a: Vector2, b: Vector2, col: Color, w: float) -> void:
		if mode > 0:
			strokes.line(a, b, col, w)
		else:
			draw_line(a, b, col, w, true)

	func _poly(pts: PackedVector2Array, col: Color, w: float) -> void:
		if mode > 0:
			strokes.poly(pts, col, w)
		else:
			draw_polyline(pts, col, w, true)

	func _arc(c: Vector2, rad: float, from: float, to: float, n: int, col: Color, w: float) -> void:
		if mode > 0:
			strokes.arc(c, rad, Vector2(from, to), n, col, w)
		else:
			draw_arc(c, rad, from, to, n, col, w, true)

	func _clipped(pts: PackedVector2Array, col: Color, w: float) -> void:
		if mode == 1:
			strokes.clipped(pts, RECT, col, w)
			return
		_cut(pts, col, w)

	func _cut(pts: PackedVector2Array, col: Color, w: float) -> void:
		var e := RECT.end
		var o := RECT.position
		var box := PackedVector2Array([o, Vector2(e.x, o.y), e, Vector2(o.x, e.y)])
		for run in Geometry2D.intersect_polyline_with_polygon(pts, box):
			_poly(run, col, w)

	## A circle cut at RECT, as the displays drew it: 72 steps.
	func _ring(c: Vector2, rad: float, col: Color, w: float) -> void:
		if mode == 1:
			strokes.circle_clipped(c, rad, RECT, col, w)
			return
		var pts := PackedVector2Array()
		for i in 73:
			var a := TAU * i / 72.0
			pts.append(c + Vector2(cos(a), sin(a)) * rad)
		_cut(pts, col, w)

	func _dot(c: Vector2, rad: float, col: Color) -> void:
		if mode > 0:
			var n := PackedFloat64Array([c.x, c.y, rad])
			strokes.hud(PackedByteArray([2]), n, Vector3(0, 0, 1), col, Color.TRANSPARENT, Vector2(0.1, 0))
		else:
			draw_circle(c, rad, col, true, -1.0, true)

	func _dashed(c: Vector2, rad: float, col: Color, w: float) -> void:
		if mode > 0:
			strokes.dashed_circle(c, rad, col, w, 36)
			return
		for i in 36:
			var a0 := TAU * i / 36
			draw_arc(c, rad, a0, a0 + TAU / 36 * 0.55, 4, col, w, true)


func run() -> void:
	var views := []
	for mode in 3:
		var v := SubViewport.new()
		v.size = Vector2i(SIZE, SIZE)
		v.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		v.disable_3d = true
		var pad := Pad.new()
		pad.mode = mode
		v.add_child(pad)
		root.add_child(v)
		views.append([v, pad])
	for n in ROUNDS:
		for v in views:
			v[1].round_no = n
			v[1].queue_redraw()
		await frames(3)
		var a: Image = views[0][0].get_texture().get_image()
		var b: Image = views[1][0].get_texture().get_image()
		var ours := _differ(a, b)
		var most: int = {0: 1, 8: 2, 9: 2}.get(n % KINDS, 0)
		var cut := _differ(a, views[2][0].get_texture().get_image())
		check(
			cut[1] <= (0 if n % KINDS else 1),
			"round %d: Godot's cuts drawn as strokes: %d bytes differ, by %d at most" % [n, cut[0], cut[1]]
		)
		check(ours[1] <= most, "round %d: %d bytes differ, by %d at most" % [n, ours[0], ours[1]])
		var args := OS.get_cmdline_user_args()
		if "--save" in args:
			var dir: String = args[args.find("--save") + 1]
			a.save_png(dir.path_join("strokes_%d_godot.png" % n))
			b.save_png(dir.path_join("strokes_%d_ours.png" % n))


## [How many bytes of the two pictures differ, the most by].
func _differ(a: Image, b: Image) -> Array:
	var da := a.get_data()
	var db := b.get_data()
	var off := 0
	var most := 0
	for i in da.size():
		if da[i] != db[i]:
			off += 1
			most = maxi(most, absi(da[i] - db[i]))
	return [off, most]
