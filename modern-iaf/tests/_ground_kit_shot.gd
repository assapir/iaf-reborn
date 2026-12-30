# Dev helper (not run by tools/test.sh): the ground equipment (modern-iaf/docs/base-furniture.md §5) close by, at the
# player's start shelter (SHOT_MISSION, default 2011: the Sufa at Ramon). SHOT_DIR/<SHOT_NAME>_<view>.png: each ramp
# vehicle of the base's rows (fuel_truck, gpu, extinguisher, tug) from its front quarter and its back quarter, both
# walls of the shelter's equipment and its pieces close by, a hose cabinet by the door, the jet with its equipment, the
# far copies from 85 m, and the pilot's view to each side. The same script runs on main (before pictures). SHOT_ONLY:
# some views, by comma. A real render:
#   flock ~/.cache/iaf-gpu-bench.lock tools/godot_window.sh IAF_DEFAULT_SETTINGS=1 SHOT_DIR=<dir> SHOT_NAME=<n> \
#     -- --log-file <temp> --resolution 1600x900 --path modern-iaf -s ../modern-iaf/tests/_ground_kit_shot.gd
extends "res://../tests/godot/base.gd"

const VEHICLES := ["fuel_truck", "gpu", "extinguisher", "tug"]
## A vehicle's camera distance (m), the height it looks at, the side it is seen from, and how far ahead the front view
## stands (the tug's front is by a wall).
const FRAME := {
	"fuel_truck": [12.5, 1.5, 1.0, 0.8],
	"gpu": [5.2, 0.9, 1.0, 0.8],
	"extinguisher": [3.0, 0.7, -1.0, 0.8],
	"tug": [5.0, 1.0, -1.0, 0.2]
}

var _cam: Camera3D
var _xf := Transform3D.IDENTITY
var _fov := 45.0


func _pre_draw() -> void:
	if is_instance_valid(_cam):
		_cam.global_transform = _xf
		RenderingServer.camera_set_transform(_cam.get_camera_rid(), _xf)
		_cam.set_perspective(_fov, 0.05, 30000.0)


func _save(name: String) -> void:
	await frames(40)
	await RenderingServer.frame_post_draw
	var path := OS.get_environment("SHOT_DIR").path_join("%s_%s.png" % [OS.get_environment("SHOT_NAME"), name])
	root.get_viewport().get_texture().get_image().save_png(path)


func _view(name: String, pos: Vector3, at: Vector3, fov: float) -> void:
	var only := OS.get_environment("SHOT_ONLY")
	if only != "" and not name in only.split(","):
		return
	_fov = fov
	_xf = Transform3D(Basis.looking_at(at - pos, Vector3.UP), pos)
	await _save(name)


func run() -> void:
	if DisplayServer.get_name() == "headless":
		check(false, "needs a window")
		return
	await require_data()
	DirAccess.make_dir_recursive_absolute(OS.get_environment("SHOT_DIR"))
	settings().show_info = false
	var mission := OS.get_environment("SHOT_MISSION")
	load("res://flight/fly.gd").start(int(mission) if mission != "" else 2011)
	var tv: Node = null
	await process_frame
	while tv == null or tv.get("flight") == null or tv.waiting_for_ground:
		await process_frame
		tv = current_scene
	await ground_streamed(tv, 30000, 20)
	await create_timer(3.0).timeout
	tv.addon.ui.visible = false
	var w: Vector3 = tv.player_world()
	var h := deg_to_rad(float(tv.flight.state().heading))
	var fwd := Vector3(sin(h), cos(h), 0)
	var right := Vector3(cos(h), -sin(h), 0)
	var jet := func(v: Vector3) -> Vector3: return tv.world_to_scene(w + fwd * v.x + right * v.y + Vector3(0, 0, v.z))
	tv.in_cockpit = false
	_cam = tv.chase
	RenderingServer.frame_pre_draw.connect(_pre_draw)
	await _view("jet_left", jet.call(Vector3(9.5, -6.2, 2.0)), jet.call(Vector3(-4, 1, 1.4)), 72.0)
	await _view("jet_right", jet.call(Vector3(9.5, 6.2, 2.0)), jet.call(Vector3(-4, -1, 1.4)), 72.0)
	await _view("ramp", jet.call(Vector3(34, -26, 5)), jet.call(Vector3(8, -6, 1)), 50.0)
	await _view("wall_left", jet.call(Vector3(-6, -4.5, 1.7)), jet.call(Vector3(-9, -10, 0.7)), 62.0)
	await _view("wall_right", jet.call(Vector3(-6, 4.5, 1.7)), jet.call(Vector3(-9, 10, 0.7)), 62.0)
	await _view("stand_nitrogen", jet.call(Vector3(-4.6, -5.2, 1.7)), jet.call(Vector3(-6.8, -10, 0.7)), 55.0)
	await _view("bench_cabinet", jet.call(Vector3(-7.6, 6.6, 1.6)), jet.call(Vector3(-9.3, 10, 0.6)), 55.0)
	await _view("far", jet.call(Vector3(80, -30, 6)), jet.call(Vector3(8, -6, 1)), 14.0)
	await _view("pilot_left", jet.call(Vector3(4, -1.2, 3.4)), jet.call(Vector3(0, -12, 0.5)), 75.0)
	await _view("pilot_right", jet.call(Vector3(4, 1.2, 3.4)), jet.call(Vector3(0, 12, 0.5)), 75.0)
	var near := {}
	for b: Dictionary in load("res://shared/terrain/airbases.gd")._bases:
		for f: Dictionary in b.get("furniture", []):
			if f.has("at") and f.kind in VEHICLES:
				var d := Vector2(float(f.at[0]) - w.x, float(f.at[1]) - w.y).length()
				if not near.has(f.kind) or d < near[f.kind][0]:
					near[f.kind] = [d, f]
	for kind: String in near:
		var f: Dictionary = near[kind][1]
		print("%s %.0f m from the jet" % [kind, near[kind][0]])
		var a := deg_to_rad(float(f.heading))
		var at: Vector3 = tv.world_to_scene(Vector3(float(f.at[0]), float(f.at[1]), w.z))
		var g = tv.scene_ground(at)
		at.y = float(g) if g != null else at.y
		var ahead := Vector3(sin(a), 0, -cos(a))
		var side := Vector3(cos(a), 0, sin(a))
		var r: float = FRAME[kind][0]
		var s: float = FRAME[kind][2]
		var a_front: float = FRAME[kind][3]
		var s_front := 1.0 if kind == "tug" else 0.6 * s
		var up := Vector3.UP * float(FRAME[kind][1])
		await _view(kind, at + (ahead * a_front + side * s_front) * r + Vector3.UP * 1.7, at + up, 45.0)
		await _view(kind + "_back", at + (ahead * -0.75 - side * 0.65 * s) * r + Vector3.UP * 1.9, at + up, 45.0)
	print("RESULT PASS")
	tv.queue_free()
	await frames(3)
