# The second screen's clicks and monitor (modern-iaf/docs/cockpit.md §9), headless (the window embedded, its size
# set by hand):
# - the monitor rule (second_screen.gd screen_of): the chosen one while connected and not the game's, else the first
#   other one, unplugged reported;
# - the Sufa on ramon_range: a click on an MFD's bottom label (real OSB 12, 14) through the window's picture presses
#   that push button (the format or its menu changes); a click on the page's middle presses none;
# - the F-35I on nevatim_range: a click on a touch area of the panoramic display taps it, in the MFDs mode and in the
#   Map mode's TSD crop; a click on the black beside the picture does nothing.
#   IAF_DEFAULT_SETTINGS=1 godot --headless --audio-driver Dummy --path modern-iaf \
#     -s ../modern-iaf/tests/test_second_screen.gd --log-file <temp>
extends "res://../tests/godot/base.gd"

## second_screen.gd and mfd.gd, loaded in run (they need the Settings autoload, which a preload here comes before).
var screen2: GDScript
var mfd_gd: GDScript


func run() -> void:
	screen2 = load("res://flight/second_screen.gd")
	mfd_gd = load("res://shared/cockpit/mfd.gd")
	_rule()
	await require_data()
	await _sufa()
	await _adir()


func _rule() -> void:
	check(screen2.screen_of(-1, 0, 3) == [1, true], "rule: none chosen, the first other than the game's")
	check(screen2.screen_of(-1, 1, 3) == [0, true], "rule: the game on the second, the first")
	check(screen2.screen_of(2, 0, 3) == [2, true], "rule: the chosen third")
	check(screen2.screen_of(2, 2, 3) == [0, true], "rule: the chosen one holds the game, the first other")
	check(screen2.screen_of(3, 0, 3) == [1, false], "rule: the chosen one unplugged, the first other, reported")


## Starts `mission` airborne in the cockpit view, with the second screen in `mode` added (1920 × 1080).
func _start(mission: String, mode: String) -> Array:
	var s := settings()
	var id := sim_mission(mission)
	load("res://flight/fly.gd").prepare(id)
	var tv: Node = await start_mission(id)
	s.mission_files_override = []
	tv.addon.out_dir = DirAccess.create_temp("modern-iaf-2nd", false).get_current_dir()
	tv.addon.result = {"pass": true}
	var pos: Vector3 = tv.rig.position + Vector3(0, 1500, 0)
	tv.rig.position = pos
	tv.flight.start(s.own_dir(), tv.player.fm_section, pos, Vector3.ZERO, Vector3(0, 200, 0), airborne_flags())
	tv.gear_down = false
	tv.throttle = 0.85
	tv.views.set_cockpit(tv.views.COCKPIT)
	tv.in_cockpit = true
	tv._apply_view()
	await fly(tv, 2.0)
	s.second_screen = mode
	var win: Window = screen2.new(tv)
	tv.addon.add_child(win)
	win.size = Vector2i(1920, 1080)
	await frames(3)
	return [tv, win]


## A left click at texture px `px` of display `i`'s picture, through the window's own handler: true when it hit.
func _click(win: Window, i: int, px: Vector2) -> bool:
	var t: TextureRect = win._pics[i]
	var r: Rect2 = (t.texture as AtlasTexture).region
	var k := minf(t.size.x / r.size.x, t.size.y / r.size.y)
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = true
	e.position = (t.size - r.size * k) / 2.0 + (px - r.position) * k
	var hit: bool = win._tap(e, t)
	await frames(2)
	return hit


func _sufa() -> void:
	var a := await _start("ramon_range", "mfds")
	var tv: Node = a[0]
	var win: Window = a[1]
	var mfd: Control = tv.cockpit.mfds[0]
	check(win._shown.size() == 2, "sufa: two MFDs on screen 2 (%d)" % win._shown.size())
	var state := func() -> Dictionary: return mfd.real.state()
	var before: Dictionary = state.call()
	var mid: Vector2 = Vector2.ONE * 66.0 * mfd.screen_px
	check(not await _click(win, 0, mid) and state.call() == before, "sufa: a click on the page presses no button")
	# Real OSBs 12 and 14 (the bottom row's TEST and FCR labels on the range) are the game's 9 and 7 (test_sim_mfd.gd
	# gid); each picks its format.
	var moved := 0
	for osb in [9, 7]:
		before = state.call()
		var hit: bool = await _click(win, 0, mfd_gd.touch_rect(osb).get_center() * mfd.screen_px)
		if hit and state.call() != before:
			moved += 1
	check(moved == 2, "sufa: a click on a bottom label presses its button (%d of 2)" % moved)
	tv.queue_free()
	await frames(5)


## A touch area of the panoramic display inside `region` (texture px), its centre; Vector2.INF without one.
func _touch(pcd: Control, region: Rect2) -> Vector2:
	for h in pcd._hits:
		var c: Vector2 = (h[0] as Rect2).get_center()
		if region.has_point(c):
			return c
	return Vector2.INF


func _adir() -> void:
	for mode in ["mfds", "map"]:
		var a := await _start("nevatim_range", mode)
		var tv: Node = a[0]
		var win: Window = a[1]
		var pcd: Control = tv.cockpit.pcd
		check(win._shown.size() == 1, "adir %s: one picture (%d)" % [mode, win._shown.size()])
		if win._shown.size() == 1:
			var r: Rect2 = (win._pics[0].texture as AtlasTexture).region
			var at := _touch(pcd, r)
			check(
				at != Vector2.INF and await _click(win, 0, at), "adir %s: a touch area tapped through screen 2" % mode
			)
			var e := InputEventMouseButton.new()
			e.button_index = MOUSE_BUTTON_LEFT
			e.pressed = true
			e.position = Vector2(1, 1)  # the black above or beside the picture
			check(not win._tap(e, win._pics[0]), "adir %s: a click off the picture does nothing" % mode)
		tv.queue_free()
		await frames(5)
