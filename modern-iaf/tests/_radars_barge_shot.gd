# Dev helper (not run by tools/test.sh): pictures of the Israeli batteries' radars (docs/ai.md §27) and of the range's
# target barge, each from the same camera on every tree. PART=radars: each radar close and with its battery from the
# air; PART=barge: the barge close, from the air and in the F-15I's targeting pod. ONLY=<kind>: one battery.
# CAM="bearing,distance,height,aim,fov": one more picture of each from there (a reference photograph's camera).
# SHOT_DIR names the folder. A real render:
#   flock ~/.cache/iaf-gpu-bench.lock tools/godot_window.sh IAF_DEFAULT_SETTINGS=1 PART=radars SHOT_DIR=<dir> -- \
#     --log-file <temp> --resolution 1600x900 --path modern-iaf -s ../modern-iaf/tests/_radars_barge_shot.gd
extends "res://tests/_ir_shot.gd"

## Flat open desert (world x, y).
const PLACE := Vector2(685500.0, 3389800.0)
const KINDS := ["iron_dome", "davids_sling", "arrow3"]
## A picture: the bearing the camera stands on from the target's nose, its distance, height and aim (m), its field of
## view.
const RADAR_CAMERAS := {
	"front": [35.0, 17.0, 3.0, 3.2, 40.0],
	"side": [90.0, 20.0, 2.0, 3.0, 40.0],
	"back": [215.0, 17.0, 4.0, 3.0, 40.0],
	"air": [50.0, 90.0, 60.0, 2.0, 25.0],
	"low": [20.0, 300.0, 110.0, 2.0, 12.0],
}
const BARGE_CAMERAS := {
	"side": [70.0, 34.0, 6.0, 1.5, 45.0], "front": [25.0, 34.0, 5.0, 1.5, 45.0], "air": [50.0, 260.0, 150.0, 1.0, 20.0]
}

var _cam: Camera3D
var _xf := Transform3D.IDENTITY
var _fov := 40.0


func _pre_draw() -> void:
	if is_instance_valid(_cam):
		_cam.global_transform = _xf
		RenderingServer.camera_set_transform(_cam.get_camera_rid(), _xf)
		_cam.set_perspective(_fov, 0.1, 30000.0)


## The free camera of picture `c` on the entity `e`.
func _view(e: Dictionary, c: Array) -> void:
	var b := deg_to_rad(float(e.heading) + c[0])
	var at: Vector3 = tv.world_to_scene(e.world)
	var eye := at + Vector3(sin(b) * c[1], c[2], -cos(b) * c[1])
	_xf = tv.global_transform * Transform3D(Basis.looking_at(at + Vector3(0, c[3], 0) - eye, Vector3.UP), eye)
	_fov = c[4]


func _free() -> void:
	tv.in_cockpit = false
	tv._apply_view()
	_cam = tv.chase
	if not RenderingServer.frame_pre_draw.is_connected(_pre_draw):
		RenderingServer.frame_pre_draw.connect(_pre_draw)


func _shots(e: Dictionary, name: String, cameras: Dictionary) -> void:
	var all := cameras.duplicate()
	if OS.has_environment("CAM"):
		all = {"photo": Array(OS.get_environment("CAM").split_floats(","))}
	for v in all:
		_view(e, all[v])
		await frames(25)
		await _grab(root, "%s_%s" % [name, v])


func _pod() -> void:
	await _radars()


func _radars() -> void:
	var ad: Node = load("res://shared/ai/air_defence.gd").of(tv)
	_put([PLACE.x, PLACE.y - 4000.0, 2500.0, 180.0])
	_clock(10.0)
	await ground_streamed(tv, 60000, 20)
	_free()
	var x := 0.0
	for kind in KINDS:
		if OS.get_environment("ONLY") not in ["", kind]:
			continue
		var p := Vector3(PLACE.x + x, PLACE.y, 0)
		x += 3000.0
		var ents: Array = ad.spawn_battery(kind, p, [[p, 5000.0]], 150.0)
		_put([p.x, p.y - 4000.0, 2500.0, 180.0])
		await ground_streamed(tv, 60000, 10)
		await fly(tv, 0.3)
		tv.frozen = true
		await _shots(ents[0], kind, RADAR_CAMERAS)
		tv.frozen = false


func run() -> void:
	if OS.get_environment("PART") != "barge":
		await super()
		return
	if DisplayServer.get_name() == "headless":
		check(false, "needs a window")
		return
	await require_data()
	dir = OS.get_environment("SHOT_DIR")
	DirAccess.make_dir_recursive_absolute(dir)
	var s := settings()
	var p: Dictionary = load("res://shared/util/pref_choices.gd").preset("everything")
	for k in p:
		s.set(k, p[k])
	s.show_info = false
	s.invulnerable = true
	s.sim_jet = "f15i"
	var id := sim_mission("hatzerim_range")
	load("res://flight/fly.gd").prepare(id)
	tv = await start_mission(id)
	s.mission_files_override = []
	tv.addon.ui.visible = false
	tv.addon.rules = {}
	tv.views.set_cockpit(tv.views.COCKPIT)
	tv.in_cockpit = true
	tv._apply_view()
	await _barge()
	print("RESULT PASS")
	tv.queue_free()
	await frames(5)


## The range's own Target 6, off the coast (the picture the mission draws).
func _barge() -> void:
	var e: Dictionary = {}
	for x in tv.runtime.entities.values():
		if String(x.name).begins_with("Target 6"):
			e = x
	check(not e.is_empty(), "Target 6")
	print("TARGET ", e.world, " heading ", e.heading, " size ", e.size, " class ", e.klass)
	tv.cockpit.mpd.show(1, "TGT_IR")
	for h in ["day", "night"]:
		for km in [5.0, 2.0]:
			_put([e.world.x, e.world.y - km * 980.0, km * 200.0, 0.0])
			_clock(HOURS[h])
			await ground_streamed(tv, 60000, 10)
			tv.weapons._eo_start(2)
			await fly(tv, 0.6)
			tv.weapons.eo.start(2, true, e.world + Vector3(0, 0, 1), tv.weapons.now)
			_zoom(8)
			if not tv.weapons.full_screen:
				tv._full_screen_key()  # the full-screen MFD: the pod's picture at the window's height
			await fly(tv, 0.3)
			await _grab(tv.eo_video, "pod_%s_%dkm" % [h, int(km)])
	tv._full_screen_key()
	_clock(10.0)
	await fly(tv, 0.3)
	tv.frozen = true
	_free()
	await _shots(e, "barge", BARGE_CAMERAS)
	tv.frozen = false
