# Dev helper (not run by tools/test.sh): pictures of our own low-poly models as the player meets them and close up:
# the two tankers from a receiver's places, the T-72, the Tehran headquarters, David's Sling's launcher, the Shahed-238,
# the prologue's missiles and the Eitam. A free camera; every setting on (pref_choices "everything"). SHOT_DIR names the
# folder, SHOT_ONLY (optional) a comma list of the names' beginnings, SHOT_BENCH=1 also prints the mean frame time over
# 600 frames at kc46_contact. A real render:
#   flock ~/.cache/iaf-gpu-bench.lock tools/godot_window.sh IAF_DEFAULT_SETTINGS=1 SHOT_DIR=<dir> -- \
#     --log-file <temp> --resolution 1600x900 --path modern-iaf -s ../modern-iaf/tests/_plain_models_shot.gd
extends "res://../tests/godot/base.gd"

## A tanker's views: the name, the eye (forward, right, up m) from `anchor` (the origin, the nozzle in contact, the
## boom's hinge), the point looked at from the same anchor, the vertical field of view (deg). `contact` is about a
## receiver pilot's eye on the boom, `astern` at pre-contact, `left` the observation place.
const TANKER_VIEWS := [
	["contact", "nozzle", Vector3(3.0, 0.0, -0.8), Vector3(20.0, 0.0, 8.0), 60.0],
	["contact_ahead", "nozzle", Vector3(3.0, 0.0, -0.8), Vector3(40.0, 4.0, 6.0), 45.0],
	["astern", "nozzle", Vector3(-12.0, 0.0, -4.0), Vector3(12.0, 0.0, 6.0), 50.0],
	["left", "origin", Vector3(-22.0, -38.0, 1.0), Vector3(-2.0, 0.0, 0.0), 60.0],
	["side", "origin", Vector3(0.0, -70.0, 0.0), Vector3.ZERO, 40.0],
	["wing_above", "origin", Vector3(-30.0, -28.0, 14.0), Vector3(-2.0, -5.0, 0.0), 45.0],
	["nose", "origin", Vector3(30.0, -16.0, 0.0), Vector3(12.0, 0.0, 1.0), 45.0],
	["rear_left", "origin", Vector3(-62.0, -42.0, 9.0), Vector3(-4.0, 0.0, -1.0), 38.0],  # No. 275 from the left rear
	["below", "origin", Vector3(8.0, 16.0, -62.0), Vector3(-1.0, 0.0, 0.0), 42.0],  # No. 275 from below
	["front_above", "origin", Vector3(34.0, -30.0, 20.0), Vector3(0.0, -4.0, 0.0), 45.0],
	["boom_end", "nozzle", Vector3(-1.5, -4.0, -0.5), Vector3(2.2, 0.0, 1.2), 50.0],  # the F-35's view of the boom
	["hinge", "hinge", Vector3(-3.0, -8.0, -4.0), Vector3(1.0, 0.0, 0.5), 55.0],
]
## The flying models: the unit's name (gltf.gd UNITS), the distances (m) of its close and its far view, the far view's
## field of view (deg).
const FLYING := [
	["SHAHED-238", 7.0, 250.0, 20.0],
	["KHEIBAR SHEKAN", 16.0, 2000.0, 20.0],
	["ARROW 2", 11.0, 2000.0, 20.0],
	["ARROW 3", 8.0, 2000.0, 20.0],
	["STUNNER", 7.0, 2000.0, 20.0],
	["EITAM", 40.0, 3000.0, 20.0],
]
## The ground models: the unit, the close view (m back, m up, aim m up), the view as met (m back, m up, deg).
const GROUND := [
	["T-72", 12.0, 3.5, 1.2, 300.0, 90.0, 12.0],
	["THAR-ALLAH HQ", 130.0, 45.0, 8.0, 8000.0, 5000.0, 1.2],
	["DAVIDS SLING LAUNCHER", 18.0, 5.0, 3.0, 500.0, 150.0, 12.0],
]

var tv: Node
var _cam: Camera3D
var _xf := Transform3D.IDENTITY
var _fov := 45.0
var _only := PackedStringArray()


func _pre_draw() -> void:
	if is_instance_valid(_cam):
		_cam.global_transform = _xf
		RenderingServer.camera_set_transform(_cam.get_camera_rid(), _xf)
		_cam.set_perspective(_fov, 0.3, 60000.0)


func _shot(name: String, eye: Vector3, at: Vector3, fov: float) -> void:
	if not _wanted(name):
		return
	_xf = Transform3D(Basis.looking_at(at - eye, Vector3.UP), eye)
	_fov = fov
	await ground_streamed(tv, 20000, 10)
	await frames(40)
	await RenderingServer.frame_post_draw
	var img := root.get_viewport().get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	img.save_png(OS.get_environment("SHOT_DIR").path_join(name + ".png"))
	print("saved ", name)


func _wanted(name: String) -> bool:
	return _only.is_empty() or Array(_only).any(func(o): return name.begins_with(o))


func run() -> void:
	var gltf = load("res://shared/util/gltf.gd")
	DirAccess.make_dir_recursive_absolute(OS.get_environment("SHOT_DIR"))
	_only = OS.get_environment("SHOT_ONLY").split(",", false)
	await require_data()
	var s := settings()
	var pc: Dictionary = load("res://shared/util/pref_choices.gd").preset("everything")
	for k in pc:
		s.set(k, pc[k])
	s.show_info = false
	s.invulnerable = true
	var id := sim_mission("ramon_range")
	load("res://flight/fly.gd").prepare(id)
	tv = await start_mission(id)
	s.mission_files_override = []
	tv.addon.out_dir = DirAccess.create_temp("modern-iaf-plain", false).get_current_dir()
	tv.addon.result = {"pass": true}  # the range's scorer would end the flight into the debrief
	tv.addon.ui.visible = false
	var j: Vector3 = tv.player_world()
	var tankers := []
	for kind in ["kc46", "reem"]:
		var at := j + Vector3(3000.0 * (tankers.size() + 1), 20000.0, 0.0)
		var t: Node = load("res://shared/ai/tanker.gd").place(tv, kind, Vector3(at.x, at.y, 0.0), 20.0)
		check(t != null, kind + " placed")
		t.visible = false
		tankers.append([kind, t])
	# The jet out of the way.
	var g = tv.mission_ground(j)
	var sp: Vector3 = tv.world_to_scene(Vector3(j.x, j.y, (float(g) if g != null else 0.0) + 3000.0))
	tv.rig.position = sp
	tv.flight.start(s.own_dir(), tv.player.fm_section, sp, Vector3.ZERO, Vector3(0, 0, -200), airborne_flags())
	tv.gear_down = false
	await ground_streamed(tv, 30000, 20)
	await fly(tv, 3.0)
	tv.in_cockpit = false
	_cam = tv.chase
	RenderingServer.frame_pre_draw.connect(_pre_draw)
	tv.frozen = true
	for t in tankers:
		await _tanker(t[0], t[1])
	# The flying models at 3,000 m, nose level; the sun side.
	var sky: Vector3 = tv.world_to_scene(Vector3(j.x + 5000.0, j.y + 15000.0, 4000.0))
	for f in FLYING:
		var n: Node3D = gltf.instance(gltf.model(gltf.UNITS[f[0]]))
		tv.add_child(n)
		n.position = sky
		var key: String = f[0].to_lower().replace(" ", "_").replace("-", "")
		var dir := Vector3(-0.75, 0.3, -0.6).normalized()
		await _shot(key + "_close", sky + dir * f[1], sky, 45.0)
		await _shot(key + "_met", sky + dir * f[2], sky, f[3])
		n.queue_free()
	for u in GROUND:
		var w := Vector3(j.x + 1500.0, j.y + 15000.0, 0.0)
		w.z = float(tv.mission_ground(w))
		var n: Node3D = gltf.instance(gltf.model(gltf.UNITS[u[0]]))
		tv.add_child(n)
		var p: Vector3 = tv.world_to_scene(w)
		n.position = p
		n.rotation.y = deg_to_rad(20.0)
		var key: String = u[0].to_lower().replace(" ", "_").replace("-", "")
		var dir: Vector3 = Vector3(-0.6, 0.0, -0.8).normalized()
		var aim: Vector3 = p + Vector3.UP * u[3]
		await _shot(key + "_close", p + dir * u[1] + Vector3.UP * u[2], aim, 45.0)
		await _shot(key + "_met", p + dir * u[4] + Vector3.UP * u[5], aim, u[6])
		n.queue_free()
	print("RESULT PASS" if failures == 0 else "RESULT FAIL")
	tv.queue_free()
	await frames(3)


## The tanker's views with its boom in the contact position (30 degrees down, the telescope at its middle).
func _tanker(kind: String, t: Node3D) -> void:
	t.visible = true
	t._pivot.basis = Basis(Vector3.RIGHT, deg_to_rad(30.0))
	t._inner.position.z = t._inner_z + (4.1 if kind == "kc46" else 3.7)
	await frames(2)
	var x := t.global_transform.orthonormalized()
	var pts := {
		"origin": x.origin,
		"hinge": t._pivot.global_position,
		"nozzle": (t.find_child("nozzle", true, false) as Node3D).global_position,
	}
	for v in TANKER_VIEWS:
		var a: Vector3 = pts[v[1]]
		var to := func(o: Vector3) -> Vector3: return a + x.basis * Vector3(o.y, o.z, -o.x)
		await _shot("%s_%s" % [kind, v[0]], to.call(v[2]), to.call(v[3]), v[4])
		if v[0] == "contact" and OS.get_environment("SHOT_BENCH") != "":
			DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
			await frames(60)
			var b0 := Time.get_ticks_usec()
			await frames(600)
			print("bench: %s %.2f ms a frame" % [kind, (Time.get_ticks_usec() - b0) / 600000.0])
	t.visible = false
