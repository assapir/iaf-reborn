# Dev helper (not run by tools/test.sh): a jet's paint, small details and chin pods from fixed cameras (docs/f16i.md
# §8.1, docs/aircraft-models.md §1.7, §5.7), each set as one of its reference photos was taken: in the air from the
# left (421), from the right (846) and from above in a turn (407), the left and the turn again with the sun on that
# side, parked, low at sunset, from below, from 300 m, and close-ups.
#   SHOT_JET: f16i (default), f16d, f15i, f15c or f35i; SHOT_LOAD: its stores, {"<station>": "<weapon id>"}
#     (default: the flight's own; the Baz's EL/L-8222 with its tanks: {"0": "cft", "4": "ell-8222"}).
#   SHOT_DIR; SHOT_SCENES: some of them, by name (SCENES); SHOT_TAG: the files' suffix.
#   SHOT_BENCH=n: the GPU time of each scene, n medians of 60 frames, vsync off.
#   flock ~/.cache/iaf-gpu-bench.lock tools/godot_window.sh IAF_DEFAULT_SETTINGS=1 SHOT_DIR=<dir> -- --log-file <temp> \
#     --audio-driver Dummy --resolution 1920x1080 --path modern-iaf -s ../modern-iaf/tests/_sufa_paint_shot.gd
extends "res://../tests/godot/base.gd"

## name: {alt (m) or agl or none (parked), roll, hour, heading, eye and look ([right, up, forward] m from the jet's
## centre, in its own frame), fov}.
const SCENES := {
	"side":
	{"alt": 3600.0, "heading": 75.0, "roll": 0.0, "eye": [-38.0, 3.0, 9.0], "look": [0.0, 0.35, -0.3], "fov": 13.5},
	"right":
	{"alt": 3600.0, "heading": 255.0, "roll": 0.0, "eye": [38.0, 2.0, 14.0], "look": [0.0, 0.35, -0.3], "fov": 13.5},
	"turn":
	{"alt": 4572.0, "heading": 60.0, "roll": -30.0, "eye": [-29.0, 20.0, -16.3], "look": [0.0, 0.2, -0.6], "fov": 18.0},
	# The same two cameras with the sun on the side they see, as in both photos.
	"side_sun":
	{"alt": 3600.0, "heading": 320.0, "hour": 15.0, "eye": [-38.0, 3.0, 9.0], "look": [0.0, 0.35, -0.3], "fov": 13.5},
	"turn_sun":
	{
		"alt": 4572.0,
		"heading": 320.0,
		"roll": -30.0,
		"hour": 15.0,
		"eye": [-29.0, 20.0, -16.3],
		"look": [0.0, 0.2, -0.6],
		"fov": 18.0
	},
	"parked": {"heading": 0.0, "eye": [-9.0, 1.7, 9.0], "look": [0.0, 1.0, 0.5], "fov": 42.0},
	"sunset":
	{
		"agl": 300.0,
		"heading": 170.0,
		"roll": 0.0,
		"hour": 17.1,
		"eye": [33.0, -1.0, 16.0],
		"look": [0.0, 0.35, -0.3],
		"fov": 15.0
	},
	"d_nose": {"alt": 3600.0, "heading": 75.0, "eye": [-7.0, 1.4, 6.0], "look": [-0.4, 0.2, 3.0], "fov": 34.0},
	"d_spine": {"alt": 3600.0, "heading": 75.0, "eye": [-5.5, 4.2, -4.5], "look": [0.0, 0.6, -0.9], "fov": 40.0},
	"d_tail": {"alt": 3600.0, "heading": 75.0, "eye": [-7.0, 2.6, -8.5], "look": [0.0, 0.8, -5.2], "fov": 38.0},
	"d_crew": {"alt": 3600.0, "heading": 75.0, "eye": [-5.0, 1.9, 3.4], "look": [0.0, 0.8, 2.0], "fov": 32.0},
	"d_tip":
	{"alt": 3600.0, "heading": 320.0, "hour": 15.0, "eye": [-7.6, 1.5, 0.4], "look": [-4.7, 0.0, -2.3], "fov": 40.0},
	"d_wing": {"alt": 3600.0, "heading": 75.0, "eye": [-7.5, 3.5, 2.5], "look": [-3.0, 0.0, -1.6], "fov": 40.0},
	"below":
	{"alt": 3600.0, "heading": 75.0, "roll": 35.0, "eye": [-30.0, -14.0, 6.0], "look": [0.0, 0.0, -0.6], "fov": 22.0},
	"far": {"alt": 3600.0, "heading": 75.0, "eye": [-280.0, 30.0, 100.0], "look": [0.0, 0.0, 0.0], "fov": 40.0},
	"d_outlet":
	{"alt": 3600.0, "heading": 320.0, "hour": 15.0, "eye": [-5.0, 0.9, 2.0], "look": [-1.0, 0.33, 1.3], "fov": 16.0},
	"d_gun": {"alt": 3600.0, "heading": 75.0, "eye": [-5.0, 0.8, 2.6], "look": [-0.8, 0.1, 1.2], "fov": 34.0},
	# The chin pods: the Litening on the right (5R), the navigation pod on the left (5L).
	"p_right":
	{"alt": 3600.0, "heading": 140.0, "hour": 15.0, "eye": [5.0, -0.9, 2.9], "look": [0.69, -0.85, 2.15], "fov": 32.0},
	"p_right_nose":
	{"alt": 3600.0, "heading": 140.0, "hour": 15.0, "eye": [2.2, -1.5, 5.6], "look": [0.65, -0.95, 2.35], "fov": 32.0},
	"p_left":
	{"alt": 3600.0, "heading": 320.0, "hour": 15.0, "eye": [-5.0, -0.9, 3.1], "look": [-0.66, -0.8, 2.35], "fov": 32.0},
	"p_left_nose":
	{"alt": 3600.0, "heading": 320.0, "hour": 15.0, "eye": [-2.2, -1.2, 5.8], "look": [-0.62, -0.85, 2.5], "fov": 32.0},
	# The Ra'am's pods (Litening left, navigation pod right) and the Baz's EL/L-8222 on its left conformal tank.
	"r_left":
	{"alt": 3600.0, "heading": 320.0, "hour": 15.0, "eye": [-5.4, -1.1, 4.0], "look": [-1.2, -1.05, 1.6], "fov": 34.0},
	"r_right":
	{"alt": 3600.0, "heading": 140.0, "hour": 15.0, "eye": [5.4, -1.1, 4.0], "look": [1.2, -1.05, 1.6], "fov": 34.0},
	# The Ra'am whole: the sun on the side seen, from above ahead (250), as 201 stands in IZE-162, IZE-180; its details.
	"i_side":
	{"alt": 3600.0, "heading": 320.0, "hour": 15.0, "eye": [-60.0, 3.0, 0.4], "look": [0.0, 0.3, 0.4], "fov": 11.3},
	"i_right":
	{"alt": 3600.0, "heading": 140.0, "hour": 15.0, "eye": [60.0, 3.0, 0.4], "look": [0.0, 0.3, 0.4], "fov": 11.3},
	"i_above": {"alt": 4572.0, "heading": 200.0, "eye": [-8.0, 17.0, 17.0], "look": [0.0, 0.0, -0.4], "fov": 42.0},
	"i_201": {"eye": [-15.45, 0.29, 5.37], "look": [-1.02, 0.72, 1.3], "fov": 30.0},
	"i_201_right": {"eye": [6.52, -0.56, 13.39], "look": [1.02, 0.0, 5.05], "fov": 42.0},
	"i_d_left":
	{"alt": 3600.0, "heading": 320.0, "hour": 15.0, "eye": [-4.6, 0.9, 5.2], "look": [-0.6, 0.38, 4.9], "fov": 28.0},
	"i_d_right":
	{"alt": 3600.0, "heading": 140.0, "hour": 15.0, "eye": [4.6, 0.9, 5.9], "look": [0.6, 0.38, 5.6], "fov": 28.0},
	"i_d_tank":
	{"alt": 3600.0, "heading": 320.0, "hour": 15.0, "eye": [-6.4, 0.7, 3.4], "look": [-1.6, 0.05, 2.1], "fov": 26.0},
	"i_d_fin":
	{"alt": 3600.0, "heading": 320.0, "hour": 15.0, "eye": [-13.0, 3.4, -4.6], "look": [0.0, 1.6, -6.3], "fov": 24.0},
	"i_d_back": {"alt": 3600.0, "heading": 200.0, "eye": [-2.5, 7.5, 1.0], "look": [0.0, 0.5, -3.4], "fov": 48.0},
	"b_left":
	{"alt": 3600.0, "heading": 320.0, "hour": 15.0, "eye": [-6.5, -0.7, 2.4], "look": [-2.0, -0.8, 0.5], "fov": 34.0},
	# The Adir's details, with the sun on the side seen; its back at a low angle, toward the sun and away from it.
	"a_d_nose":
	{"alt": 3600.0, "heading": 320.0, "hour": 15.0, "eye": [-6.5, 1.2, 7.4], "look": [-0.5, 0.25, 4.6], "fov": 34.0},
	"a_d_intake":
	{"alt": 3600.0, "heading": 320.0, "hour": 15.0, "eye": [-7.0, 0.6, 3.6], "look": [-1.3, 0.0, 1.0], "fov": 34.0},
	"a_d_tail":
	{"alt": 3600.0, "heading": 320.0, "hour": 15.0, "eye": [-9.0, 2.2, -8.8], "look": [-1.2, 0.8, -5.2], "fov": 34.0},
	"a_d_back":
	{"alt": 3600.0, "heading": 320.0, "hour": 15.0, "eye": [-4.0, 6.5, 5.0], "look": [-0.3, 0.4, 0.6], "fov": 46.0},
	"a_sheen":
	{"alt": 3600.0, "heading": 180.0, "hour": 9.0, "eye": [9.0, 3.6, -11.0], "look": [0.0, 0.4, 0.0], "fov": 40.0},
	# As 930 (from the right), 901 (from above in a turn) and 901 again (taxiing) were photographed.
	"a_right":
	{"alt": 3600.0, "heading": 140.0, "hour": 15.0, "eye": [25.1, 2.7, 5.2], "look": [0.0, 0.3, 0.6], "fov": 36.0},
	"a_turn":
	{
		"alt": 3600.0,
		"heading": 320.0,
		"roll": -34.0,
		"hour": 13.0,
		"eye": [-57.0, 46.0, -60.0],
		"look": [0.0, 0.3, 0.6],
		"fov": 9.0
	},
	"a_parked": {"heading": 320.0, "eye": [-34.0, -1.1, 32.0], "look": [0.0, 0.3, 0.9], "fov": 15.8},
	"a_d_below":
	{
		"alt": 3600.0,
		"heading": 320.0,
		"roll": 60.0,
		"hour": 15.0,
		"eye": [-7.0, -9.0, 1.0],
		"look": [0.0, 0.0, -0.4],
		"fov": 60.0
	},
}
## jet -> its free flight and home.
const FLIGHTS := {
	"f16i": ["ramon_free", "Ramon"],
	"f16d": ["ramat_david_free", "David"],
	"f15i": ["hatzerim_free", "Hatzerim"],
	"f15c": ["tel_nof_free", "TelNof"],
	"f35i": ["nevatim_free", "Nevatim"],
}

var tv: Node
var _sc := {}
var _start_kind := ""


func run() -> void:
	await require_data()
	var s := settings()
	var pc: Dictionary = load("res://shared/util/pref_choices.gd").preset("everything")
	for k in pc:
		s.set(k, pc[k])
	s.show_info = false
	s.language = "en"
	s.antialiasing = "msaa4"
	s.upscaling = "off"
	DirAccess.make_dir_recursive_absolute(OS.get_environment("SHOT_DIR"))
	RenderingServer.frame_pre_draw.connect(_pre_draw)
	var only := OS.get_environment("SHOT_SCENES").split(",", false)
	for name: String in SCENES:
		if only.is_empty() or name in only:
			await _scene(name)
	RenderingServer.frame_pre_draw.disconnect(_pre_draw)
	if is_instance_valid(tv):
		tv.queue_free()
	await frames(3)


func _pre_draw() -> void:
	if not is_instance_valid(tv) or not _sc.has("eye"):
		return
	var cam: Camera3D = tv.chase
	var yaw: Basis = tv.rig.global_basis.orthonormalized()
	var at: Vector3 = tv.rig.global_position
	var e: Vector3 = at + yaw * Vector3(_sc.eye[0], _sc.eye[1], -_sc.eye[2])
	var l: Vector3 = at + yaw * Vector3(_sc.look[0], _sc.look[1], -_sc.look[2])
	var xf := Transform3D(Basis.looking_at(l - e, Vector3.UP), e)
	cam.global_transform = xf
	RenderingServer.camera_set_transform(cam.get_camera_rid(), xf)
	cam.set_perspective(_sc.fov, 0.3, 200000.0)


func _start(kind: String) -> void:
	var s := settings()
	if is_instance_valid(tv):
		tv.queue_free()
		await frames(5)
	var jet := OS.get_environment("SHOT_JET") if OS.has_environment("SHOT_JET") else "f16i"
	s.set_jet(jet)
	s.sim_jet = jet
	IafPilotLog.set_loadout(s.records_db(), s.pilot(), jet, OS.get_environment("SHOT_LOAD"))
	var id := sim_mission(FLIGHTS[jet][0])
	var fc := {
		"flight": 1,
		"home": FLIGHTS[jet][1],
		"area": "desert",
		"seed": 7,
		"start": kind,
		"year": 2026,
		"start_day": 80,
		"start_min": 720
	}
	check(load("res://flight/fly.gd").prepare_free(id, fc), "the start set up")
	s.free_combat = fc
	seed(7)
	tv = await start_mission(id)
	IafPilotLog.set_loadout(s.records_db(), s.pilot(), jet, "")
	s.mission_files_override = []
	tv.addon.rules = {}
	await seconds(3.0)
	tv.fm_stopped = true
	if tv.addon.get("ui") != null:
		tv.addon.ui.visible = false


func _scene(name: String) -> void:
	_sc = {}
	var sc: Dictionary = SCENES[name]
	var air: bool = sc.has("alt") or sc.has("agl")
	var kind := "air" if air else "runway"
	if kind != _start_kind:
		_start_kind = kind
		await _start(kind)
	tv.runtime.misc["0x460"] = float(sc.get("hour", 12.0)) * 3600.0 - tv.runtime.now
	tv._tod_t = -INF
	tv.frozen = true
	if air:
		tv.gear_down = false
		tv.rig.position = tv.world_to_scene(Vector3(655000, 3400000, sc.get("alt", 3000.0)))
		tv.rig.basis = Basis.from_euler(Vector3(0.0, -deg_to_rad(sc.heading), -deg_to_rad(sc.get("roll", 0.0))))
		await frames(20)
		await ground_streamed(tv, 120000, 30)
		if sc.has("agl"):
			var h = tv.terrain.height_at(tv.rig.position)
			tv.rig.position.y = float(h) + float(sc.agl)
			await ground_streamed(tv, 120000, 30)
	tv.in_cockpit = false
	tv._apply_view()
	_sc = sc
	await ground_streamed(tv, 60000, 60)
	await frames(150)  # the exposure settles (2 s)
	var tag := OS.get_environment("SHOT_TAG")
	await save_shot(OS.get_environment("SHOT_DIR").path_join("%s%s.png" % [name, "_" + tag if tag != "" else ""]))
	var n := int(OS.get_environment("SHOT_BENCH"))
	if n > 0:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		var ms := []
		for i in n:
			ms.append(await _gpu())
		ms.sort()
		print(
			(
				"BENCH %s: GPU %.2f ms (%.2f to %.2f), textures %.1f MB"
				% [
					name,
					ms[n / 2],
					ms[0],
					ms[-1],
					RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED) / 1e6
				]
			)
		)


func _gpu() -> float:
	var out := []
	var vps := [root.get_viewport_rid()]
	for v: SubViewport in root.find_children("*", "SubViewport", true, false):
		vps.append(v.get_viewport_rid())
	for r in vps:
		RenderingServer.viewport_set_measure_render_time(r, true)
	await frames(12)
	for i in 60:
		await process_frame
		var t := 0.0
		for r in vps:
			t += RenderingServer.viewport_get_measured_render_time_gpu(r)
		out.append(t)
	out.sort()
	return out[30]
