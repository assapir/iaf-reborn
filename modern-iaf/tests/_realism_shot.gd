# Dev helper (not run by tools/test.sh): the look study's six fixed scenes (docs/graphics-research.md §3.13): the Sufa
# parked at noon, in flight at noon at 15,000 ft, low over Be'er Sheva at noon, low at sunset, its cockpit at noon with
# the sun from the side, and the Baz's cockpit low at sunset. Each scene is held still and drawn once per variant.
#   SHOT_DIR; SHOT_SCENES: some of them, by name (SCENES); SHOT_VARIANTS: "name=part+part;name=..." of RealLook.PARTS
#   ("before=" none; the default: before= and after=all); SHOT_SET: key=value,... settings.
#   SHOT_BENCH=n: each variant's GPU time against the first's, n alternating pairs of 60 frames, vsync off.
#   flock ~/.cache/iaf-gpu-bench.lock tools/godot_window.sh IAF_DEFAULT_SETTINGS=1 SHOT_DIR=<dir> -- --log-file <temp> \
#     --audio-driver Dummy --resolution 1920x1080 --path modern-iaf -s ../modern-iaf/tests/_realism_shot.gd
extends "res://../tests/godot/base.gd"

## name: {flight: [unit, its Scramble mission, its base, start], at [E, N] (UTM m), alt (m) or agl, heading, roll,
## pitch, hour, eye and look ([right, up, forward] m from the jet) with fov, or head ([yaw, pitch] rad: the cockpit)}.
const SUFA_RUNWAY := ["f16i", "ramon_free", "Ramon", "runway"]
const SUFA_AIR := ["f16i", "ramon_free", "Ramon", "air"]
const BAZ_AIR := ["f15c", "tel_nof_free", "TelNof", "air"]
const SCENES := {
	"parked": {"flight": SUFA_RUNWAY, "hour": 12.0, "eye": [-9.0, 1.7, 9.0], "look": [0.0, 1.0, 0.5], "fov": 42.0},
	"flight":
	{
		"flight": SUFA_AIR,
		"at": [655000, 3400000],
		"alt": 4572.0,
		"heading": 20.0,
		"roll": -18.0,
		"hour": 12.0,
		"eye": [-13.0, 4.5, 9.0],
		"look": [0.0, 0.0, 0.0],
		"fov": 45.0
	},
	"side":
	{
		"flight": SUFA_AIR,
		"at": [655000, 3400000],
		"alt": 3600.0,
		"heading": 75.0,
		"roll": -4.0,
		"hour": 12.0,
		"eye": [-14.0, 1.6, -0.6],
		"look": [0.0, 0.2, -0.6],
		"fov": 40.0
	},
	"adir":
	{
		"flight": ["f35i", "nevatim_free", "Nevatim", "air"],
		"at": [655000, 3400000],
		"alt": 4572.0,
		"heading": 20.0,
		"roll": -18.0,
		"hour": 12.0,
		"eye": [-15.0, 5.0, 11.0],
		"look": [0.0, 0.0, 0.0],
		"fov": 45.0
	},
	"baz":
	{
		"flight": ["f15c", "tel_nof_free", "TelNof", "air"],
		"at": [655000, 3400000],
		"alt": 4572.0,
		"heading": 20.0,
		"roll": -18.0,
		"hour": 12.0,
		"eye": [-15.0, 5.0, 11.0],
		"look": [0.0, 0.0, 0.0],
		"fov": 45.0
	},
	"side_barak":
	{
		"flight": ["f16d", "ramat_david_free", "David", "air"],
		"at": [655000, 3400000],
		"alt": 3600.0,
		"heading": 280.0,
		"roll": -4.0,
		"hour": 14.0,
		"eye": [-14.0, 2.0, -0.6],
		"look": [0.0, 0.2, -0.6],
		"fov": 45.0
	},
	"side_baz":
	{
		"flight": BAZ_AIR,
		"at": [655000, 3400000],
		"alt": 3600.0,
		"heading": 280.0,
		"roll": -4.0,
		"hour": 14.0,
		"eye": [-19.0, 2.0, -0.6],
		"look": [0.0, 0.2, -0.6],
		"fov": 45.0
	},
	"side_raam":
	{
		"flight": ["f15i", "hatzerim_free", "Hatzerim", "air"],
		"at": [655000, 3400000],
		"alt": 3600.0,
		"heading": 280.0,
		"roll": -4.0,
		"hour": 14.0,
		"eye": [-19.0, 2.0, -0.6],
		"look": [0.0, 0.2, -0.6],
		"fov": 45.0
	},
	"side_adir":
	{
		"flight": ["f35i", "nevatim_free", "Nevatim", "air"],
		"at": [655000, 3400000],
		"alt": 3600.0,
		"heading": 280.0,
		"roll": -4.0,
		"hour": 14.0,
		"eye": [-15.0, 2.0, -0.6],
		"look": [0.0, 0.2, -0.6],
		"fov": 45.0
	},
	"outside_night":
	{
		"flight": SUFA_AIR,
		"at": [655000, 3400000],
		"alt": 3600.0,
		"heading": 75.0,
		"hour": 22.0,
		"eye": [-14.0, 1.6, -0.6],
		"look": [0.0, 0.2, -0.6],
		"fov": 40.0
	},
	"town":
	{
		"flight": SUFA_AIR,
		"at": [671500, 3458500],
		"agl": 260.0,
		"heading": 30.0,
		"roll": 25.0,
		"hour": 12.0,
		"eye": [6.0, 6.0, -19.0],
		"look": [0.0, -1.0, 8.0],
		"fov": 55.0
	},
	"sunset":
	{
		"flight": SUFA_AIR,
		"at": [655000, 3400000],
		"agl": 150.0,
		"heading": 330.0,
		"roll": -10.0,
		"hour": 17.1,
		"eye": [-14.0, 2.0, 8.0],
		"look": [0.0, 0.0, 0.0],
		"fov": 45.0
	},
	"cockpit":
	{
		"flight": SUFA_AIR,
		"at": [655000, 3400000],
		"alt": 4572.0,
		"heading": 70.0,
		"roll": -8.0,
		"hour": 13.0,
		"head": [-0.42, -0.42],
		"fov": 80.0
	},
	"cockpit_ahead":
	{"flight": SUFA_AIR, "at": [655000, 3400000], "alt": 4572.0, "heading": 70.0, "hour": 13.0, "head": [0.0, -0.15]},
	"cockpit_night":
	{"flight": SUFA_AIR, "at": [655000, 3400000], "alt": 4572.0, "heading": 70.0, "hour": 22.0, "head": [0.0, -0.15]},
	"cockpit_raam":
	{
		"flight": ["f15i", "hatzerim_free", "Hatzerim", "air"],
		"at": [655000, 3400000],
		"alt": 4572.0,
		"heading": 70.0,
		"hour": 13.0,
		"head": [-0.15, -0.25]
	},
	"cockpit_adir":
	{
		"flight": ["f35i", "nevatim_free", "Nevatim", "air"],
		"at": [655000, 3400000],
		"alt": 4572.0,
		"heading": 70.0,
		"hour": 13.0,
		"head": [-0.15, -0.25]
	},
	"cockpit_sunset":
	{"flight": BAZ_AIR, "at": [655000, 3400000], "agl": 200.0, "heading": 310.0, "hour": 17.1, "head": [-0.15, -0.25]},
}

var tv: Node
var _sc := {}
var _flight := []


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
	for kv in OS.get_environment("SHOT_SET").split(",", false):
		var p := kv.split("=")
		var cur = s.get(p[0])
		s.set(p[0], (p[1] == "true") if cur is bool else (float(p[1]) if cur is float else p[1]))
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
	var yaw := Basis(Vector3.UP, tv.rig.global_basis.get_euler().y)
	var at: Vector3 = tv.rig.global_position
	var e: Vector3 = at + yaw * Vector3(_sc.eye[0], _sc.eye[1], -_sc.eye[2])
	var l: Vector3 = at + yaw * Vector3(_sc.look[0], _sc.look[1], -_sc.look[2])
	var xf := Transform3D(Basis.looking_at(l - e, Vector3.UP), e)
	cam.global_transform = xf
	RenderingServer.camera_set_transform(cam.get_camera_rid(), xf)
	cam.set_perspective(_sc.fov, 0.3, 200000.0)


func _start(f: Array) -> void:
	var s := settings()
	if is_instance_valid(tv):
		tv.queue_free()
		await frames(5)
	s.set_jet(f[0])
	s.sim_jet = f[0]
	var id := sim_mission(f[1])
	var fc := {
		"flight": 1,
		"home": f[2],
		"area": "desert",
		"seed": 7,
		"start": f[3],
		"year": 2026,
		"start_day": 80,
		"start_min": 720
	}
	check(load("res://flight/fly.gd").prepare_free(id, fc), "the start set up")
	s.free_combat = fc
	seed(7)
	tv = await start_mission(id)
	s.mission_files_override = []
	tv.addon.rules = {}
	await seconds(3.0)
	tv.fm_stopped = true
	if tv.addon.get("ui") != null:
		tv.addon.ui.visible = false


func _scene(name: String) -> void:
	_sc = {}
	var sc: Dictionary = SCENES[name]
	if sc.flight != _flight:
		_flight = sc.flight
		await _start(_flight)
	tv.runtime.misc["0x460"] = float(sc.hour) * 3600.0 - tv.runtime.now
	tv._tod_t = -INF
	tv.frozen = true
	if sc.has("at"):
		tv.gear_down = false
		tv.rig.position = tv.world_to_scene(Vector3(sc.at[0], sc.at[1], sc.get("alt", 3000.0)))
		tv.rig.basis = Basis.from_euler(
			Vector3(deg_to_rad(sc.get("pitch", 0.0)), -deg_to_rad(sc.heading), -deg_to_rad(sc.get("roll", 0.0)))
		)
		await frames(20)
		await ground_streamed(tv, 120000, 30)
		if sc.has("agl"):
			var h = tv.terrain.height_at(tv.rig.position)
			tv.rig.position.y = float(h) + float(sc.agl)
			await ground_streamed(tv, 120000, 30)
	tv.in_cockpit = sc.has("head")
	if tv.in_cockpit:
		tv.views.set_cockpit(tv.views.COCKPIT)
		tv.views.snap = Vector2(sc.head[0], sc.head[1])
	tv._apply_view()
	_sc = sc
	await ground_streamed(tv, 60000, 60)
	var look: GDScript = load("res://shared/util/real_look.gd")
	var variants := []
	var spec := OS.get_environment("SHOT_VARIANTS")
	for v in (spec if spec != "" else "before=;after=all").split(";", false):
		var p := v.split("=")
		variants.append([p[0], look.PARTS if p[1] == "all" else Array(p[1].split("+", false))])
	for v in variants:
		look.use(tv, v[1])
		await frames(150)  # the exposure settles (2 s)
		await save_shot(OS.get_environment("SHOT_DIR").path_join("%s_%s.png" % [name, v[0]]))
	var n := int(OS.get_environment("SHOT_BENCH"))
	if n > 0:
		await _bench(name, variants, n, look)
	look.use(tv, [])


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


func _bench(name: String, variants: Array, n: int, look: GDScript) -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	for v in variants.slice(1):
		var d := []
		var b0 := []
		for i in n:
			look.use(tv, variants[0][1])
			var a: float = await _gpu()
			look.use(tv, v[1])
			var b: float = await _gpu()
			b0.append(a)
			d.append(b - a)
		d.sort()
		b0.sort()
		print(
			(
				"BENCH %s %s: base %.2f ms, %+.2f ms (quartiles %+.2f / %+.2f)"
				% [name, v[0], b0[n / 2], d[n / 2], d[n / 4], d[3 * n / 4]]
			)
		)
