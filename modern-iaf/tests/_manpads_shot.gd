# Dev helper (not run by tools/test.sh): pictures of the shoulder-fired teams and of the enemy sites' missiles just
# after launch (docs/ai.md §15.4), each from the same camera on every tree. PART=teams: each team close, at rest, aiming
# and after its shot; PART=missiles: each missile in flight; PART=pod: the teams in the F-15I's targeting pod by night
# and by day. SHOT_DIR names the folder. A real render:
#   flock ~/.cache/iaf-gpu-bench.lock tools/godot_window.sh IAF_DEFAULT_SETTINGS=1 PART=teams SHOT_DIR=<dir> -- \
#     --log-file <temp> --resolution 1600x900 --path modern-iaf -s ../modern-iaf/tests/_manpads_shot.gd
extends "res://tests/_ir_shot.gd"

## Flat open desert (world x, y).
const PLACE := Vector2(685500.0, 3389800.0)
const TEAMS := ["igla", "strela"]
## Site: the seconds after its launch, the camera's distance (m).
const MISSILES := {"s300": [0.8, 9.0], "tor": [0.5, 3.8], "igla": [0.35, 2.2], "strela": [0.35, 2.2]}
## A team's cameras: the bearing, the distance and the height (m).
const CAMERAS := {
	"front": [35.0, 4.2, 1.5], "side": [90.0, 4.2, 1.2], "back": [215.0, 4.2, 1.7], "air": [60.0, 12.0, 9.0]
}

var ad: Node
var _cam: Camera3D
var _xf := Transform3D.IDENTITY
var _fov := 40.0


func _pre_draw() -> void:
	if is_instance_valid(_cam):
		_cam.global_transform = _xf
		RenderingServer.camera_set_transform(_cam.get_camera_rid(), _xf)
		_cam.set_perspective(_fov, 0.05, 30000.0)


## The free camera at `eye` looking at `at` (scene).
func _view(eye: Vector3, at: Vector3) -> void:
	_xf = tv.global_transform * Transform3D(Basis.looking_at(at - eye, Vector3.UP), eye)


## The free camera round the ground point `at` (world): on bearing `brg` (degrees), `back` m off, `up` m high.
func _around(at: Vector3, brg: float, back: float, up: float, aim := 0.95) -> void:
	var b := deg_to_rad(brg)
	_view(tv.world_to_scene(at + Vector3(sin(b) * back, cos(b) * back, up)), tv.world_to_scene(at + Vector3(0, 0, aim)))


func _free() -> void:
	tv.in_cockpit = false
	tv._apply_view()
	_cam = tv.chase
	if not RenderingServer.frame_pre_draw.is_connected(_pre_draw):
		RenderingServer.frame_pre_draw.connect(_pre_draw)


## A site of `kind` facing north at `off` m from PLACE: its record (air_defence.gd).
func _site(kind: String, off: Vector2) -> Dictionary:
	var p := PLACE + off
	return ad.site_of(ad.spawn(kind, Vector3(p.x, p.y, 0), 0.0)[0])


## The part of site `s` that fires.
func _shooter(s: Dictionary) -> int:
	for i in s.units.size():
		if s.units[i] != null:
			return i
	return 0


func _pod() -> void:
	ad = load("res://shared/ai/air_defence.gd").of(tv)
	_put([PLACE.x, PLACE.y + 4000.0, 2500.0, 0.0])
	_clock(10.0)
	await ground_streamed(tv, 60000, 20)
	match OS.get_environment("PART"):
		"teams":
			await _teams()
		"missiles":
			await _missiles()
		"pod":
			await _pods()


func _teams() -> void:
	_free()
	var x := 0.0
	for kind in TEAMS:
		var s := _site(kind, Vector2(x, 0))
		x += 200.0
		var e: Dictionary = s.ents[0]
		_put([e.world.x, e.world.y - 9000.0, 4000.0, 180.0])
		await fly(tv, 0.5)
		tv.frozen = true
		await _team(e, kind + "_rest")
		tv.frozen = false
		# The jet ahead, 1.6 km up at 3 km: the crew's track, held long enough to raise the launcher.
		_put([e.world.x + 300.0, e.world.y + 2500.0, e.world.z + 1200.0, 0.0])
		s.aim = String(tv.runtime.player_entity().key)
		for i in 8:
			await fly(tv, 0.1)
			s.aim = String(tv.runtime.player_entity().key)
		tv.frozen = true
		await _team(e, kind + "_aim")
		tv.frozen = false
		ad._launch(s, 0, String(tv.runtime.player_entity().key))
		await fly(tv, 2.0)
		tv.frozen = true
		await _team(e, kind + "_fired")
		tv.frozen = false


func _team(e: Dictionary, name: String) -> void:
	for v in CAMERAS:
		var c: Array = CAMERAS[v]
		_around(e.world, c[0], c[1], c[2])
		await frames(25)
		await _grab(root, "%s_%s" % [name, v])


func _missiles() -> void:
	_free()
	var x := 0.0
	for kind in MISSILES:
		var s := _site(kind, Vector2(x, 0))
		x += 600.0
		var i := _shooter(s)
		var at: Vector3 = s.ents[i].world
		_put([at.x + 1200.0, at.y + 3000.0, at.z + 1500.0, 90.0])
		await fly(tv, 0.2)
		ad._launch(s, i, String(tv.runtime.player_entity().key))
		check(not s.flying.is_empty(), kind + " launches")
		if s.flying.is_empty():
			continue
		await fly(tv, MISSILES[kind][0])
		tv.frozen = true
		var n: Node3D = s.flying[0][0].get_meta("node")
		var c := n.position
		var side := n.basis.x.normalized()
		for v in ["side", "near"]:
			var d: float = MISSILES[kind][1] * (1.0 if v == "side" else 0.75)
			var out := side if v == "side" else (side - n.basis.z.normalized() * 0.9 + Vector3.UP * 0.35).normalized()
			_view(c - out * d if v == "near" and (c - out * d).y > (c + out * d).y else c + out * d, c)
			await frames(25)
			await _grab(root, "missile_%s_%s" % [kind, v])
		tv.frozen = false


## The teams in the pod's narrow view from 5 km, by night and by day (white hot).
func _pods() -> void:
	tv.cockpit.mpd.show(1, "TGT_IR")
	var x := 0.0
	for kind in TEAMS:
		var s := _site(kind, Vector2(x, 0))
		x += 200.0
		var at: Vector3 = s.ents[0].world
		for h in ["night", "day"]:
			for km in [5.0, 1.5]:
				_put([at.x, at.y - km * 980.0, at.z + km * 200.0, 0.0])
				_clock(HOURS[h])
				await ground_streamed(tv, 60000, 10)
				tv.weapons._eo_start(2)
				await fly(tv, 0.6)
				tv.weapons.eo.start(2, true, at + Vector3(0, 0, 1), tv.weapons.now)
				_zoom(8)
				if not tv.weapons.full_screen:
					tv._full_screen_key()  # the full-screen MFD: the pod's picture at the window's height
				await fly(tv, 0.3)
				await _grab(tv.eo_video, "pod_%s_%s_%dkm" % [kind, h, int(km)])
