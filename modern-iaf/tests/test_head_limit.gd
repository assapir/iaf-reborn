# The head's yaw limit (Settings.head_yaw_max, docs/views.md §4.4): in each jet's cold start-up flight the mouse look,
# the pan keys, the F2 back view and the padlock stop at ±155°, the head stays at the stop under more input, and a
# double right-click still centres it. The original game's head (Settings' base: INF) still wraps all the way round.
#   IAF_DEFAULT_SETTINGS=1 godot --headless --audio-driver Dummy --path modern-iaf \
#     -s ../modern-iaf/tests/test_head_limit.gd --log-file <temp>
extends "res://../tests/godot/base.gd"

const MISSIONS := "converted/modern-iaf/missions"
const JETS := {"f16i": "ramon_startup", "f16": "ramat_david_startup", "f35i": "nevatim_startup"}
const LIMIT := 155.0
const VIEWS := "res://shared/terrain/views.gd"  # loaded in run(): its terrain.gd needs the autoloads


func run() -> void:
	await require_data()
	var base = load("res://shared/settings.gd").new()
	check(base.head_yaw_max() == INF, "the original game: no yaw limit")
	base.free()
	var v = load(VIEWS).new()
	v.look_by(Vector2(3.5, 0.0))
	check(is_equal_approx(v.head.x, 3.5 - TAU), "the original game: the mouse turns the head round the back")
	_padlock()
	for id in JETS:
		var tv := await _start(JETS[id])
		var lim := deg_to_rad(LIMIT)
		check(is_equal_approx(tv.views.yaw_max, lim), "%s: the yaw limit is %.0f°" % [id, LIMIT])
		_mouse(tv, id, lim)
		var views = tv.views
		# The pan keys (and the hat's free look): held far past the stop, the head waits there.
		for cmd in [23, 24]:
			views.pan(cmd, true)
			views.update(10.0)
			var held: float = views.head_angles().x
			views.pan(cmd, false)
			var want := lim if cmd == 23 else -lim
			check(
				is_equal_approx(held, want) and is_equal_approx(views.head.x, want),
				"%s: the pan key %d stops at %.0f° (%.1f°)" % [id, cmd, rad_to_deg(want), rad_to_deg(held)]
			)
		views.set_cockpit(views.COCKPIT)
		views.update(10.0)
		check(views.head_angles() == Vector2.ZERO, "%s: back to straight ahead after the pans" % id)
		views.snap_key(180, 0)
		check(is_equal_approx(views.head_angles().x, lim), "%s: F2 looks back as far as the stop" % id)
		views.snap_key(-1)


## A right drag far past each stop, more drags at the stop, then a double right-click.
func _mouse(tv: Node, id: String, lim: float) -> void:
	var right := InputEventMouseButton.new()
	right.button_index = MOUSE_BUTTON_RIGHT
	right.pressed = true
	tv._unhandled_input(right)
	var drag := InputEventMouseMotion.new()
	var px: float = 0.1 * tv.cockpit.focal_length() / tv.MOUSE_LOOK_GAIN  # 0.1 rad of head per drag
	for side in [1.0, -1.0]:
		var seen := []
		drag.relative = Vector2(px * side, 0.0)
		for i in 120:  # 12 rad: round the back twice from either stop if it were not held
			tv._unhandled_input(drag)
			seen.append(tv.views.head.x)
		var past: Array = seen.filter(func(x): return absf(x) > lim + 1e-6)
		var last: Array = seen.slice(100)
		check(
			past.is_empty() and last.all(func(x): return is_equal_approx(x, lim * side)),
			"%s: the mouse stops the head at %.0f°, still there under more drag" % [id, rad_to_deg(lim * side)]
		)
	right.pressed = false
	tv._unhandled_input(right)
	right.pressed = true
	right.double_click = true
	tv._unhandled_input(right)
	right.pressed = false
	right.double_click = false
	tv._unhandled_input(right)
	tv.views.update(10.0)
	check(tv.views.head_angles() == Vector2.ZERO, "%s: a double right-click centres the head" % id)


## The padlock on a target across the tail: the limited head eases to the stop on its own side and holds there; the
## original's head follows the target round the back.
func _padlock() -> void:
	var player := Node3D.new()
	var target := Node3D.new()
	root.add_child(player)
	root.add_child(target)
	for lim in [deg_to_rad(LIMIT), INF]:
		var v = load(VIEWS).new()
		v.yaw_max = lim
		v.player = player
		v.set_padlock(target)
		v.head = Vector2(0.5, 0.0)
		var worst := 0.0
		for i in 400:  # the target sweeps across the tail, from 170° right to 172° left
			_aim(target, lerpf(170.0, 188.0, i / 399.0))
			v.update(1.0 / 60.0)
			worst = maxf(worst, absf(v.head.x))
		if lim < PI:
			check(
				worst <= lim + 1e-6 and absf(v.head.x - lim) < 0.01,
				(
					"padlock: the head holds at the stop on its side (%.1f°, worst %.1f°)"
					% [rad_to_deg(v.head.x), rad_to_deg(worst)]
				)
			)
			_aim(target, 200.0)  # 160° left: well clear of dead astern, the head goes to the target's side
			for i in 400:
				v.update(1.0 / 60.0)
			check(absf(v.head.x + lim) < 0.01, "padlock: a target 160° left takes the head to the left stop")
		else:
			check(
				v.head.x < -2.9, "the original game: the padlock follows round the back (%.1f°)" % rad_to_deg(v.head.x)
			)
	player.queue_free()
	target.queue_free()


## The target 1 km away at `deg` right of the nose (the player at the origin, level, nose north).
func _aim(target: Node3D, deg: float) -> void:
	var a := deg_to_rad(deg)
	target.position = Vector3(sin(a), 0.0, -cos(a)) * 1000.0


func _start(mission: String) -> Node:
	var s := settings()
	var m: Dictionary = s.load_json(s.assets_dir().path_join(MISSIONS).path_join(mission + ".json"))
	load("res://flight/fly.gd").set_jet(m)
	s.mission_files_override = [{"name": mission, "data": m}]
	var tv: Node = await start_mission(int(m.sim.menu_id))
	s.mission_files_override = []
	await frames(5)
	return tv
