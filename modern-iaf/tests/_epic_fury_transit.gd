# Dev helper (not run by tools/test.sh): the Epic Fury map (modern-iaf/docs/terrain.md §18) flown as a transit. The jet
# (frozen, moved by the script) goes from Nevatim east at TRANSIT_ALT m over Jordan and Iraq to Kermanshah, down to
# 300 m over the target area, and back to the Iraq–Jordan border, at TRANSIT_SPEED m/s of sim time (default 1,000: the
# top time compression × 4 of 250 m/s). Every TRANSIT_CHECK_M m it waits for the ground there (the terrain's nodes
# within 8 km at full detail) and checks the height under the jet (terrain.gd height_at and IafHeights) and that it
# is above the ground. Prints the heights, the frame times and the memory along the way; RESULT PASS when every
# check holds. Needs `iaf-sim terrain-iran`.
#   IAF_DEFAULT_SETTINGS=1 godot --headless --path modern-iaf --log-file <t> \
#     -s ../modern-iaf/tests/_epic_fury_transit.gd -- --at 691678 3454398 9000 80 0
extends "res://../tests/godot/base.gd"

## The route's turning points in UTM 36N (PROJ): Nevatim (35.01° E, 31.21° N), the Jordan–Iraq border (39.2° E,
## 32.3° N), Kermanshah (47.07° E, 34.31° N), back to the border.
const ROUTE := [[691483, 3454616], [1084200, 3590620], [1799318, 3887548], [1084200, 3590620]]


func run() -> void:
	if not settings().has_converted("terrain/iran/meta.json"):
		check(false, "the Epic Fury map is built (iaf-sim terrain-iran)")
		quit()
		return
	var tv: Node = await start_mission(-1)
	tv.frozen = true
	tv.fm_stopped = true
	var terrain: Node = tv.terrain
	check(terrain._extras.size() == 1, "the map beside the theatre")
	var speed := float(_env("TRANSIT_SPEED", "1000"))
	var step := float(_env("TRANSIT_CHECK_M", "20000"))
	var alt := float(_env("TRANSIT_ALT", "9000"))
	var pts: Array[Vector2] = []
	for p in ROUTE:
		pts.append(Vector2(p[0], p[1]))
	var bad := 0
	var worst_ms := 0.0
	var t_all := Time.get_ticks_msec()
	for leg in pts.size() - 1:
		var a: Vector2 = pts[leg]
		var b: Vector2 = pts[leg + 1]
		var n := maxi(1, ceili(a.distance_to(b) / step))
		for k in n + 1:
			var w := a.lerp(b, float(k) / n)
			# 300 m over the ground at Kermanshah, the cruise height elsewhere.
			var target := leg == 1 and k == n
			var p: Vector3 = tv.world_to_scene(Vector3(w.x, w.y, alt))
			tv.rig.position = Vector3(p.x, alt, p.z)
			# The sim time this step takes at the speed: frames until then, at least the ground's load.
			var t0 := Time.get_ticks_msec()
			var frames_n := 0
			var frame_max := 0.0
			while Time.get_ticks_msec() - t0 < int(step / speed * 1000.0) or not terrain.ground_ready():
				var f0 := Time.get_ticks_usec()
				await process_frame
				frame_max = maxf(frame_max, (Time.get_ticks_usec() - f0) / 1000.0)
				frames_n += 1
				if Time.get_ticks_msec() - t0 > 60000:
					break
			worst_ms = maxf(worst_ms, frame_max)
			var h = terrain.height_at(tv.rig.position)
			var hr = IafHeights.height(Vector3(w.x, w.y, 0))
			if target and h != null:
				tv.rig.position.y = float(h) + 300.0
				await frames(5)
			var ok: bool = (
				h != null and hr != null and absf(float(h) - float(hr)) < 1.0 and tv.rig.position.y > float(h)
			)
			if not ok:
				bad += 1
			print(
				(
					"TRANSIT leg %d %3d/%d  %.0f E %.0f N  ground %s / %s m  ready %s  frames %d (max %.0f ms)  mem %.0f MB"
					% [
						leg,
						k,
						n,
						w.x,
						w.y,
						"-" if h == null else "%.0f" % h,
						"-" if hr == null else "%.0f" % hr,
						terrain.ground_ready(),
						frames_n,
						frame_max,
						Performance.get_monitor(Performance.MEMORY_STATIC) / 1e6
					]
				)
			)
	check(bad == 0, "the ground under the jet at every point (%d without)" % bad)
	print("TRANSIT done in %.0f s, longest frame %.0f ms" % [(Time.get_ticks_msec() - t_all) / 1000.0, worst_ms])
	quit()
