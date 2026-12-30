# Dev helper (not run by tools/test.sh): an F-16's cockpit with its small details off and on
# (shared/cockpit/cockpit3d_details.gd), the jet held still: the same-angle view, straight ahead by day and at night,
# and close-ups, as <view>_before.png and <view>_after.png.
#   SHOT_DIR; SHOT_JET (f16i, f16d); SHOT_VIEWS: some of them, by name (VIEWS); SHOT_BENCH=n: instead, the GPU time of
#   the details in each view, all and part by part, in n rounds.
#   flock ~/.cache/iaf-gpu-bench.lock tools/godot_window.sh IAF_DEFAULT_SETTINGS=1 SHOT_DIR=<dir> -- --log-file <temp> \
#     --audio-driver Dummy --resolution 1920x1080 --path modern-iaf -s ../modern-iaf/tests/_cockpit_details_shot.gd
extends "res://../tests/godot/base.gd"

const JETS := {"f16i": ["ramon_free", "Ramon"], "f16d": ["ramat_david_free", "David"]}
## name: a camera in the cockpit model's frame (x right, y up, z aft, m), `at` the point it looks at or its own yaw,
## pitch and roll, the vertical field of view; or `head`: the pilot's own eye, looking [yaw, pitch].
const VIEWS := {
	"same_angle":
	{"eye": [0.226792, 0.860213, -2.845060], "turn": [-0.448011, 0.646823, -0.100337], "fov": 60.35, "hour": 16.0},
	"ahead": {"head": [0.0, -0.15], "hour": 13.0},
	"down": {"head": [0.0, -0.55], "hour": 13.0},
	"display": {"eye": [-0.10, 0.70, -3.30], "at": [-0.150, 0.485, -3.70], "fov": 34.0, "hour": 13.0},
	"dials": {"eye": [0.03, 0.66, -3.28], "at": [0.0, 0.385, -3.66], "fov": 36.0, "hour": 13.0},
	"left_console": {"eye": [-0.12, 0.74, -3.00], "at": [-0.42, 0.20, -3.24], "fov": 46.0, "hour": 13.0},
	"sill": {"eye": [0.02, 0.82, -3.05], "at": [0.42, 0.39, -3.12], "fov": 44.0, "hour": 13.0},
	"shroud": {"eye": [0.05, 0.75, -3.25], "at": [0.24, 0.54, -3.70], "fov": 40.0, "hour": 13.0},
	"seat": {"eye": [0.05, 0.95, -3.15], "at": [0.0, 0.10, -2.95], "fov": 60.0, "hour": 13.0},
	"night": {"head": [0.0, -0.15], "hour": 22.0},
}

## The details' parts, as _bench measures them.
const PARTS := ["all", "wear", "glass", "marks", "fittings"]


class Eye:
	extends Node
	var tv: Node
	var body: Node3D
	var v := {}

	func _process(_dt: float) -> void:
		if not v.has("eye"):
			return
		var o = tv.cockpit_origin
		var par: Node3D = o.rig if o != null else tv.rig
		var e := Vector3(v.eye[0], v.eye[1], v.eye[2])
		var b := Basis.IDENTITY
		if v.has("at"):
			b = Basis.looking_at(Vector3(v.at[0], v.at[1], v.at[2]) - e)
		else:
			b = Basis.from_euler(Vector3(v.turn[0], v.turn[1], v.turn[2]))
		tv.camera.transform = (
			(par.global_transform.affine_inverse() * body.global_transform * Transform3D(b, e)).orthonormalized()
		)
		tv.camera.set_perspective(v.fov, tv.camera.near, tv.camera.far)


var tv: Node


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
	s.invulnerable = true
	var jet := OS.get_environment("SHOT_JET")
	jet = "f16i" if jet == "" else jet
	s.set_jet(jet)
	s.sim_jet = jet
	var id := sim_mission(JETS[jet][0])
	var fc := {"flight": 1, "home": JETS[jet][1], "area": "desert", "seed": 7, "start": "air", "year": 2026}
	fc.merge({"start_day": 172, "start_min": 720})
	check(load("res://flight/fly.gd").prepare_free(id, fc), "the start set up")
	s.free_combat = fc
	seed(7)
	tv = await start_mission(id)
	s.mission_files_override = []
	tv.addon.rules = {}
	await seconds(8.0)  # the displays are up
	check(not tv.flight.state().on_ground, "the jet is in the air, its systems on")
	tv.fm_stopped = true
	tv.frozen = true
	tv.gear_down = false
	tv.in_cockpit = true
	tv.views.set_cockpit(tv.views.COCKPIT)
	tv.addon.kneeboard.set_raised(false)
	tv.addon.ui.visible = false
	tv.rig.position = tv.world_to_scene(Vector3(690000, 3600000, 6000))
	tv.rig.basis = Basis.from_euler(Vector3(0.0166, -deg_to_rad(160.0), 0.05))
	var details = tv.cockpit_3d.details
	check(details != null, "the cockpit has its details")
	var eye := Eye.new()
	eye.process_priority = 4  # after the flight placed its camera, before cockpit_origin.gd (5) copies it
	eye.tv = tv
	eye.body = (tv.cockpit_origin.rig if tv.cockpit_origin != null else tv.rig).find_child(
		"f16_cockpit3d_body", true, false
	)
	root.add_child(eye)
	var only := OS.get_environment("SHOT_VIEWS").split(",", false)
	await frames(20)
	await ground_streamed(tv, 120000, 30)
	for name: String in VIEWS:
		if not only.is_empty() and name not in only:
			continue
		var v: Dictionary = VIEWS[name]
		tv.runtime.misc["0x460"] = float(v.hour) * 3600.0 - tv.runtime.now
		tv._tod_t = -INF
		tv._tod_cockpit_set = false  # the cockpit's own night too
		tv.cockpit_3d.body_off = v.has("eye")
		var look: Array = v.get("head", [0.0, -0.3])
		tv.views.snap = Vector2(look[0], look[1])
		eye.v = v
		tv._apply_view()
		await frames(180)  # the exposure settles
		var n := int(OS.get_environment("SHOT_BENCH"))
		if n > 0:
			await _bench(name, n, details)
			continue
		for on in [false, true]:
			details.use(on)
			await frames(20)
			var file := "%s_%s.png" % [name, "after" if on else "before"]
			await save_shot(OS.get_environment("SHOT_DIR").path_join(file))
	eye.queue_free()
	tv.queue_free()
	await frames(3)


## The GPU time of all the details, and of each part alone, over the cockpit without them: n times each beside a
## measure without them (turning about, the median of 20 frames: a drifting clock then weighs on both
## alike), the world beyond the jet drawn with SHOT_WORLD=1 only, vsync off: as measured, and (Linux's i915 gives the
## clock) brought to the GPU's full clock.
func _bench(name: String, n: int, details: RefCounted) -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	if OS.get_environment("SHOT_WORLD") != "1":
		for c: Camera3D in root.find_children("*", "Camera3D", true, false):
			c.far = 8.0
	var vps := [root.get_viewport_rid()]
	for sv: SubViewport in root.find_children("*", "SubViewport", true, false):
		vps.append(sv.get_viewport_rid())
	for r in vps:
		RenderingServer.viewport_set_measure_render_time(r, true)
	var times := {"none": []}
	var raw := {"none": []}
	var clocks := 0.0
	var count := 0
	for i in n:
		for part: String in PARTS:
			var got := {}
			var plain := {}
			for now: String in ["none", part] if i % 2 == 0 else [part, "none"]:
				_only(details, now)
				await frames(8)
				var out := []
				var as_is := []
				for k in 20:
					await process_frame
					var t := 0.0
					for r in vps:
						t += RenderingServer.viewport_get_measured_render_time_gpu(r)
					var k_now := _clock()
					clocks += k_now
					count += 1
					as_is.append(t)
					out.append(t * k_now)
				out.sort()
				as_is.sort()
				got[now] = out[10]
				plain[now] = as_is[10]
			times.get_or_add(part, []).append(got[part] - got.none)
			times.none.append(got.none)
			raw.get_or_add(part, []).append(plain[part] - plain.none)
			raw.none.append(plain.none)
	_only(details, "all")
	for part: String in times:
		var t: Array = times[part]
		var w: Array = raw[part]
		t.sort()
		w.sort()
		var m := t.size()
		var row := [name, part, w[m / 2], w[m / 4], w[3 * m / 4], t[m / 2], t[m / 4], t[3 * m / 4]]
		print("BENCH %s %s: %+.2f ms (%+.2f / %+.2f), at the full clock %+.2f (%+.2f / %+.2f)" % row)
	print("BENCH %s: the clock %.0f %% of the full one" % [name, 100.0 * clocks / count])


## The GPU's clock now as a share of its full one (1 where the system does not tell).
func _clock() -> float:
	for card in ["card0", "card1"]:
		var dir := "/sys/class/drm/%s/" % card
		if FileAccess.file_exists(dir + "gt_act_freq_mhz"):
			var now := FileAccess.get_file_as_string(dir + "gt_act_freq_mhz").to_float()
			return now / FileAccess.get_file_as_string(dir + "gt_RP0_freq_mhz").to_float() if now > 0.0 else 1.0
	return 1.0


func _only(d: RefCounted, part: String) -> void:
	var is_on := func(p: String) -> bool: return part in ["all", p]
	d._model.visible = true
	for p in d._worn:
		p.set_shader_parameter("worn", float(is_on.call("wear")))
	for h in d._hosts:
		h[0].next_pass = h[1] if is_on.call("glass") else null
	for mi in d._model.find_children("*", "MeshInstance3D", true, false):
		mi.visible = is_on.call(String(mi.name).trim_prefix("DETAIL_"))
