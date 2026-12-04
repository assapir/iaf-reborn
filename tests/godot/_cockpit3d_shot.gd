# Dev helper (not run by tools/test.sh): the F-16's 3D cockpit (Extras "Cockpit": 3D; docs/cockpit.md "3D cockpit") in a
# real render, the Barak's and the Sufa's: straight ahead, looking up a little (8°), left, right, down at the MFDs (25°
# down), into the footwell (55° down), at the left and right consoles (45° left / right, 50° down), the left sill (100°
# left, 35° down) and back left (150°), and the Real HUD over a ground unit 8 km ahead. C3D_LOOK=2d takes the same
# frames with the 2D panel (side by side). The scene is _cockpit_show_shot.gd's cockpit_f16_day (Settings at their
# defaults, the switch set here); C3D_HOUR=22 the night (the mission then starts at night: pass `-- --hour 22` too).
# C3D_JET=f35i: the F-35I's instead (_f35i). C3D_ONLY=panel takes only the lamps and displays: the master caution and
# fire lamps lit, the gear down, an emitter and a launching one on the RWR scope; looking down at the panel, at the RWR
# scope and at the gear panel. C3D_ONLY=down: the head at its lowest (60° down, the camera 72°), straight, 40° left and
# right, with the pilot's body's cost (_body_cost). C3D_ONLY=hud: only ahead, looking up 8° (the HUD's frame against the
# sky) and ahead zoomed in to the true size. C3D_HUD=original: the original HUD (default the Real HUD). C3D_ALL=1: every
# graphics option at its best (_showcase_shot.gd AFTER), as a player with everything on sees it. C3D_SIM=1: Modern IAF's
# cockpits (modern-iaf/sim_settings.gd on its own cockpit dirs, `iaf-sim own`'s, test_cockpit_no_panel.gd), files named
# sim; run it with --path modern-iaf (the sim's strings and fonts) and it flies over the sim's theatre (_sim_spec).
# C3D_SET=key=value,…: Settings for the run (as _cockpit_show_shot.gd's SHOW_SET), e.g.
# C3D_SET=briefing_map=modern,real_mfds=real for the Extras' OpenStreetMap map and real MFDs.
#   flock ~/.cache/iaf-gpu-bench.lock tools/godot_window.sh IAF_DEFAULT_SETTINGS=1 SHOW_OUT=$PWD/.shots/c3d -- \
#     --log-file /tmp/c3d.log --resolution 1920x1080 --path iaf-reborn -s ../tests/godot/_cockpit3d_shot.gd
extends "res://../tests/godot/_cockpit_show_shot.gd"

## [name, head yaw, head pitch] (deg; + right, + up).
const HEADS := [
	["front", 0.0, 0.0],
	["up", 0.0, 8.0],
	["left", -80.0, -30.0],
	["right", 80.0, -30.0],
	["down", 0.0, -25.0],
	["footwell", 0.0, -55.0],
	["console", -45.0, -50.0],
	["console_r", 45.0, -50.0],
	["sill", -100.0, -35.0],
	["back", -150.0, -5.0]
]


func run() -> void:
	if DisplayServer.get_name() == "headless":
		check(false, "needs a window")
		return
	out = OS.get_environment("SHOW_OUT")
	DirAccess.make_dir_recursive_absolute(out)
	# Under --path modern-iaf the autoload already is the sim's Settings (set_script again would drop its timed log).
	var sim_already: bool = settings().own_dir().ends_with("converted/own")
	if OS.get_environment("C3D_SIM") == "1" and not sim_already:  # first: the new script starts from its defaults
		var t: GDScript = load("res://../tests/godot/test_cockpit_no_panel.gd")
		t.use_sim_settings(settings(), settings().assets_dir().path_join("converted/own/cockpits"))
	var two_d := OS.get_environment("C3D_LOOK") == "2d"
	look = "sim" if OS.get_environment("C3D_SIM") == "1" else ("2d" if two_d else "3d")
	if OS.get_environment("C3D_ALL") == "1":  # every graphics option at its best (_showcase_shot.gd AFTER): as played
		for k in AFTER:
			settings().set(k, AFTER[k])
	for kv in OS.get_environment("C3D_SET").split(",", false):  # key=value Settings (as SHOW_SET)
		var p := kv.split("=")
		settings().set(p[0], str_to_var(p[1]) if str_to_var(p[1]) != null else p[1])
	settings().show_info = false
	settings().cockpit_3d = "original" if two_d else "3d"
	settings().hud_style = _env("C3D_HUD", "real")
	var hour := float(OS.get_environment("C3D_HOUR")) if OS.get_environment("C3D_HOUR") != "" else 10.5
	if OS.get_environment("C3D_JET") == "f35i":
		await _f35i(hour)
		return
	for variant in ["barak", "sufa"]:
		settings().f16_variant = variant
		var spec: Array = COCKPITS.cockpit_f16_day.duplicate()
		spec[2] = hour
		_sim_spec(spec)
		await _cockpit_scene("f16_" + variant, spec)
		if OS.get_environment("C3D_ONLY") == "panel":
			await _panel(variant)
			continue
		if OS.get_environment("C3D_ONLY") == "down":  # the look-down at the free look's limit (views.gd pitch_min)
			await _look_down("f16_" + variant)
			continue
		for h in HEADS.slice(1):
			if OS.get_environment("C3D_ONLY") == "hud" and h[0] != "up":
				continue
			tv.views.snap = Vector2(deg_to_rad(h[1]), deg_to_rad(h[2]))
			await _settle()
			await _shot("f16_%s_%s" % [variant, h[0]], 0.0)
		tv.views.snap = null
		if OS.get_environment("C3D_ONLY") == "hud":  # ahead, zoomed in to the true size
			var zoom: float = tv.cockpit.zoom
			tv.cockpit.zoom = tv.cockpit.ZOOM_MAX
			tv.views.snap = Vector2.ZERO
			await _settle()
			await _shot("f16_%s_zoom" % variant, 0.0)
			tv.views.snap = null
			tv.cockpit.zoom = zoom
		else:
			await _target(variant)
	settings().jet_id = -1


## The head at its lowest, straight, 40° left and right: a picture and the pilot's body's cost in each.
func _look_down(jet: String) -> void:
	for h in [["lookdown", 0.0, -60.0], ["lookdown_l", -40.0, -60.0], ["lookdown_r", 40.0, -60.0]]:
		tv.views.snap = Vector2(deg_to_rad(h[1]), deg_to_rad(h[2]))
		await _settle()
		await _shot("%s_%s" % [jet, h[0]], 0.0)
		await _body_cost(jet + " " + h[0])
	tv.views.snap = null


## The pilot's body's GPU cost in this view (cockpit3d.gd, Settings.cockpit_pilot_body).
func _body_cost(view: String) -> void:
	var body: Node3D = tv.cockpit_3d.pilot_body
	if body != null:
		await _gpu_cost(body, "BODY " + view)


## The frame's GPU time (the scene's and the node's viewports) with the node shown and hidden, each the mean of 60
## frames, twice.
func _gpu_cost(node: Node3D, tag: String) -> void:
	var vps := [tv.get_viewport().get_viewport_rid(), node.get_viewport().get_viewport_rid()]  # the scene, the cockpit's
	for vp in vps:
		RenderingServer.viewport_set_measure_render_time(vp, true)
	var ms := []
	for shown in [true, false, true, false]:
		node.visible = shown
		await frames(10)
		var t := 0.0
		for i in 60:
			await frames(1)
			for vp in vps:
				t += RenderingServer.viewport_get_measured_render_time_gpu(vp)
		ms.append(t / 60.0)
	node.visible = true
	print("%s: GPU %.3f ms shown, %.3f ms hidden" % [tag, (ms[0] + ms[2]) / 2.0, (ms[1] + ms[3]) / 2.0])


## C3D_JET=f35i C3D_ONLY=consoles: the consoles whole from the seat (ahead, the seat's look down, down left and right
## along each console), from above and behind the seat (the eye moved 0.32 m up and 0.30 m aft, the rig's frame) and
## from over the headrest (0.22 m up, 0.40 m aft: the user's simulator photo's viewpoint), and the display close up.
func _f35i_consoles(c: Control, tag: String) -> void:
	var src := GDScript.new()
	src.source_code = (
		"extends Node\nvar cam: Camera3D\nvar rig: Node3D\nvar by := Vector3.ZERO\n\nfunc _process(_d):\n"
		+ "\tif by != Vector3.ZERO:\n\t\tcam.global_position = rig.global_transform * "
		+ "(rig.global_transform.affine_inverse() * cam.global_position + by)\n"
	)
	src.reload()
	var lift := Node.new()
	lift.set_script(src)
	lift.cam = tv.camera
	lift.rig = tv.rig
	lift.process_priority = 20  # after the view and the 3D cockpit placed the eye
	tv.add_child(lift)
	for v in [
		["ahead", 0.0, 0.0, 0.6, Vector3.ZERO],
		["seat", 0.0, -22.0, 0.6, Vector3.ZERO],
		["down_left", -32.0, -38.0, 0.6, Vector3.ZERO],
		["down_right", 32.0, -38.0, 0.6, Vector3.ZERO],
		["above", 0.0, -52.0, 0.6, Vector3(0.0, 0.32, 0.30)],
		["headrest", 0.0, -30.0, 0.6, Vector3(0.0, 0.22, 0.40)],
		["display", 0.0, -14.0, 0.72, Vector3.ZERO]
	]:
		c.zoom = v[3]
		lift.by = v[4]
		tv.views.snap = Vector2(deg_to_rad(v[1]), deg_to_rad(v[2]))
		await _settle()
		await _shot("f35i_%s_%s" % [tag, v[0]], 0.0)
	lift.queue_free()
	tv.views.snap = null
	settings().f35i_slot = -1
	settings().jet_id = -1


## C3D_JET=f35i C3D_ONLY=match: the 3D cockpit through a camera fitted to a photo (C1b round 6, the user's simulator
## photo; the fit: docs/f35i.md §4.1 "Display and hood"; C3D_BODY=0: without the pilot's body, as the photo's empty
## cab). C3D_MATCH = "x y z pitch yaw roll vfov": the camera's place from the eye in the model's metres (x right, y
## ahead, z up), its aim (deg; pitch + up, yaw + right, roll + right wing down) and its vertical field of view (deg),
## the photo's frame upright. The camera turns 90° so the portrait
## frame fills a landscape window (--resolution 1920x1067 for a 1104 x 1986 photo frame): turn the picture 90° back
## (magick -rotate -90).
func _f35i_match() -> void:
	var m := MatchCam.new()
	m.cam = tv.camera
	m.rig = tv.cockpit_origin.rig if tv.cockpit_origin != null else tv.rig
	m.root = tv.cockpit_3d.get_child(0)
	var eye: Array = tv.cockpit_3d.meta.eye
	m.eye = Vector3(eye[0], eye[1], eye[2])
	m.spec = OS.get_environment("C3D_MATCH").split_floats(" ", false)
	m.process_priority = 2  # after the flight scene placed the camera, before cockpit_origin.gd (5) copies it
	tv.add_child(m)
	tv.cockpit.hud.visible = false
	if OS.get_environment("C3D_BODY") == "0":
		tv.cockpit_3d.body_off = true
	await _settle()
	await _shot("f35i_match", 0.0)
	m.queue_free()
	settings().f35i_slot = -1
	settings().jet_id = -1


## The fitted camera, set each frame (C3D_ONLY=match).
class MatchCam:
	extends Node
	var cam: Camera3D
	var rig: Node3D  ## the rig the cockpit model hangs in (the main world's or cockpit_origin.gd's)
	var root: Node3D  ## the model's glb root
	var eye: Vector3
	var spec: PackedFloat64Array

	## A model point (metres about the eye, x right, y ahead, z up), or a direction, in the rig's frame: the glb
	## holds the model at half size about its eye, in glTF's axes.
	func _rig(p: Vector3, point := true) -> Vector3:
		var t := rig.global_transform.affine_inverse() * root.global_transform
		var g := Vector3(p.x, p.z, -p.y)
		return t * (eye + g / 2.0) if point else (t.basis * g).normalized()

	func _process(_d: float) -> void:
		var p := deg_to_rad(spec[3])
		var yaw := deg_to_rad(spec[4])
		var roll := deg_to_rad(spec[5])
		var d := Vector3(sin(yaw) * cos(p), cos(yaw) * cos(p), sin(p))
		var r0 := Vector3(cos(yaw), -sin(yaw), 0.0)
		var u0 := r0.cross(d)
		var r := r0 * cos(roll) + u0 * sin(roll)
		var u := r.cross(d)
		# Turned 90°: the picture's right is the photo's up.
		cam.transform = Transform3D(
			Basis(_rig(u, false), -_rig(r, false), -_rig(d, false)), _rig(Vector3(spec[0], spec[1], spec[2]))
		)
		cam.keep_aspect = Camera3D.KEEP_WIDTH
		cam.set_perspective(spec[6], 0.02, cam.far)


## C3D_SIM=1: a free flight (the sim has none of the original's missions) over its own theatre, in UTM metres:
## 1,500 m over the Negev west of Beersheba, heading 60° toward the city and Nevatim, at C3D_HOUR.
func _sim_spec(spec: Array) -> void:
	if look == "sim":
		spec[2] = float(OS.get_environment("C3D_HOUR")) if OS.get_environment("C3D_HOUR") != "" else 10.5
		spec[1] = -1  # a free flight: its clock sets the cockpit's night (terrain_view.gd _update_time_of_day)
		spec[3] = [655000.0, 3445000.0]
		spec[4] = 1500.0
		spec[5] = 60.0


## A ground unit 8 km ahead, about 11° under the nose: the Real HUD over it.
func _target(variant: String) -> void:
	var site := _ground_unit(tv)
	if site.is_empty():
		return
	var st: Dictionary = tv.flight.state()
	var w = tv.weapons
	var own: Dictionary = w.own()
	var o := {"pos": own.pos, "fwd": own.fwd}
	var p := _place(tv, w, site, o, 8000.0)
	print("target at ", p, " jet alt ", st.position)
	await _settle()
	await _shot("f16_%s_target" % variant, 0.0)


## The lamps and displays (cockpit3d.gd _setup_instruments) with something to show.
func _panel(variant: String) -> void:
	var c: Control = tv.cockpit
	c.indicators[0] = true
	c.indicators[1] = true
	tv.gear_down = true
	tv.gear_legs = [2, 2, 2]
	var own: Vector2 = c.state.world
	var h := deg_to_rad(float(c.state.heading))
	c.rwr = [
		{"type": 300, "pos": own + Vector2(sin(h + 0.6), cos(h + 0.6)) * 15000.0, "launch": false, "active": true},
		{"type": 100, "pos": own + Vector2(sin(h - 1.9), cos(h - 1.9)) * 25000.0, "launch": true, "active": true},
	]
	# The displays' SubViewports' GPU time (and an MFD's, to compare).
	var vps := {"MFD_L": c.mfds[0].get_parent()}
	for name in tv.cockpit_3d.displays:
		vps[name] = tv.cockpit_3d.displays[name].get_parent()
	for name in vps:
		RenderingServer.viewport_set_measure_render_time(vps[name].get_viewport_rid(), true)
	for v in [
		["panel", 0.0, -25.0],
		["rwr", -11.0, -20.0],
		["eyebrow", -24.0, -8.0],
		["gear", -28.0, -42.0],
		["ehsi", 0.0, -45.0],
		["ded", 9.0, -17.0]
	]:
		tv.views.snap = Vector2(deg_to_rad(v[1]), deg_to_rad(v[2]))
		await _settle()
		await _shot("f16_%s_%s" % [variant, v[0]], 0.0)
	await _gauges(variant)
	for name in vps:
		var rid: RID = vps[name].get_viewport_rid()
		print("GPU %-12s %.3f ms" % [name, RenderingServer.viewport_get_measured_render_time_gpu(rid)])
	tv.views.snap = null


## The ADI in a right turn on the ILS (30° bank, a standard-rate turn, a slight skid, the localizer right and the jet
## high), the right auxiliary console's gauges and the pilot fault list (a fuel leak, flag 10): the state written
## each frame between the flight's write and the 3D cockpit's read (process priority 5).
func _gauges(variant: String) -> void:
	var c: Control = tv.cockpit
	var c3: Node3D = tv.cockpit_3d
	var src := GDScript.new()
	src.source_code = (
		"extends Node\nvar c: Control\nvar vals := {}\nvar bars = null\n\nfunc _process(_d):\n"
		+ "\tc.state.merge(vals, true)\n\tif bars != null:\n\t\tc.state.better.pnp_bars = bars\n"
	)
	src.reload()
	var forcer := Node.new()
	forcer.set_script(src)
	forcer.c = c
	forcer.vals = {"roll": 30.0, "yaw_rate_dps": 3.0, "lateral_g": 0.06, "normal_g": 1.15}
	forcer.bars = Vector2(0.48, 0.43)  # 1.2° left of the localizer, 0.3° high (of ±2.5° / ±0.7°)
	forcer.process_priority = 5
	tv.add_child(forcer)
	var flags: Array = c.damage_flags
	flags[10] = true
	c.indicators[0] = false
	c.indicators[1] = false
	# The right auxiliary console's gauges about the EPU fuel gauge (HYD PRESS A / B, LOX, cabin, EPU).
	var epu: Node3D = c3._anims.filter(func(a): return a[2][0].prop == "f16/cockpit/hydrazine-minutes")[0][0]
	var adi := c3.find_child("ADI_glide-slope-index", true, false) as Node3D
	var zoom: float = c.zoom
	for v in [["adi", adi], ["aux", epu], ["pfd", c3.find_child("PFD_screen", true, false)]]:
		c.zoom = c.ZOOM_MAX if v[0] != "aux" else (c.ZOOM_MAX + zoom) / 2.0  # the true size; the console wider
		tv.views.snap = await _head_at(v[1])
		await _settle()
		await _shot("f16_%s_%s" % [variant, v[0]], 0.0)
	# The ADI level, no turn, no skid, no ILS: the turn needle and the ball centred, the bars hidden.
	forcer.vals = {"roll": 0.0, "yaw_rate_dps": 0.0, "lateral_g": 0.0, "normal_g": 1.0}
	tv.gear_down = false
	tv.views.snap = await _head_at(adi)
	await _settle()
	await _shot("f16_%s_adi_level" % variant, 0.0)
	c.zoom = zoom
	flags[10] = false
	forcer.queue_free()


## The head snap (yaw, pitch; rad) that brings `n` to the screen's middle: Newton steps on its place on the screen.
func _head_at(n: Node3D) -> Vector2:
	var s := Vector2(0.0, -0.4)
	var mid: Vector2 = tv.camera.get_viewport().get_visible_rect().size / 2.0
	for i in 3:
		var p: Vector2 = await _seen_at(n, s)
		var jx: Vector2 = (await _seen_at(n, s + Vector2(0.02, 0.0)) - p) / 0.02
		var jy: Vector2 = (await _seen_at(n, s + Vector2(0.0, 0.02)) - p) / 0.02
		s += Transform2D(jx, jy, Vector2.ZERO).affine_inverse().basis_xform(mid - p)
	return s


## Where `n` shows on the screen with the head at `s`.
func _seen_at(n: Node3D, s: Vector2) -> Vector2:
	tv.views.snap = s
	await frames(2)
	return tv.camera.unproject_position(n.global_position)


## C3D_JET=f35i: the F-35I's (by day; C3D_HOUR=22 its night scene): ahead, down at the panoramic display, left, right,
## both again with the throttle in afterburner and the stick full right and pulled (_moved), back, back left, the left
## canopy rail where it runs on over the cockpit-view model's (rail), and the gear panel with the lamps lit; the
## SubViewports' GPU time.
func _f35i(hour: float) -> void:
	var spec: Array = (COCKPITS.cockpit_f35i_night if hour >= 20.0 else COCKPITS.cockpit_f35i_day).duplicate()
	_sim_spec(spec)
	await _cockpit_scene("f35i", spec)
	var c: Control = tv.cockpit
	if OS.get_environment("C3D_ONLY") == "cost":  # the 3D cockpit model's frame cost from the seat (cockpit.md)
		for v in [["ahead", 0.0, 0.0, 0.6], ["seat", 0.0, -22.0, 0.6]]:
			c.zoom = v[3]
			tv.views.snap = Vector2(deg_to_rad(v[1]), deg_to_rad(v[2]))
			await _settle()
			await _gpu_cost(tv.cockpit_3d, "COST %s %s" % [v[0], "night" if hour >= 20.0 else "day"])
		tv.views.snap = null
		settings().f35i_slot = -1
		settings().jet_id = -1
		return
	if OS.get_environment("C3D_ONLY") == "down":
		await _look_down("f35i")
		settings().f35i_slot = -1
		settings().jet_id = -1
		return
	if OS.get_environment("C3D_ONLY") == "consoles":  # the consoles whole (C1b round 3)
		await _f35i_consoles(c, "night" if hour >= 20.0 else "day")
		return
	if OS.get_environment("C3D_ONLY") == "match":  # the user's simulator photo's camera (C1b round 6)
		await _f35i_match()
		return
	if OS.get_environment("C3D_ONLY") == "controls":  # the seat's view and each panel close up (C1b), [yaw, pitch, zoom]
		var tag := "night" if hour >= 20.0 else "day"
		# [name, the node aimed at (none: the head's yaw and pitch as given), yaw, pitch (deg, added), zoom]
		for v in [
			["seat", "", 0.0, -22.0, 0.6],
			["seat_down", "", 0.0, -30.0, 0.6],
			["pedestal", "MASTER_ARM", 4.0, 0.0, 2.2],
			["left_fwd", "PARK_BRAKE", 2.0, 2.5, 2.4],
			["cheek_l", "HOOK", 0.0, 0.0, 3.0],
			["right_fwd", "ZEROIZE", -3.0, 0.0, 2.4],
			["console_l_fwd", "FCS_RESET", -2.0, 0.0, 2.0],
			["console_l_eng", "VS_BIT", 0.0, 0.0, 2.2],
			["console_l_start", "CABIN_PRESS", 0.0, -2.0, 2.2],
			["console_r", "STICK_ACTIVE", 0.0, 0.0, 1.6],
			["wall_l", "DEFOG", 0.0, 0.0, 2.0],
			["wall_r", "MDC", 0.0, 0.0, 2.0],
			["seat_front", "EJECT_HANDLE", 0.0, 0.0, 1.2],
			["bow", "", 0.0, 12.0, 0.6]
		]:
			c.zoom = v[4]
			var h := Vector2.ZERO
			var mi := tv.cockpit_3d.find_child(v[1], true, false) as MeshInstance3D if v[1] != "" else null
			for i in 4 if mi != null else 0:
				tv.views.snap = h
				await frames(2)
				var d: Vector3 = (
					tv.cockpit_3d.camera.global_transform.affine_inverse()
					* (mi.global_transform * mi.get_aabb().get_center())
				)
				h += Vector2(-atan2(-d.x, -d.z), atan2(d.y, Vector2(d.x, d.z).length()))
			tv.views.snap = h + Vector2(deg_to_rad(v[2]), deg_to_rad(v[3]))
			await _settle()
			await _shot("f35i_%s_%s" % [tag, v[0]], 0.0)
		tv.views.snap = null
		settings().f35i_slot = -1
		settings().jet_id = -1
		return
	var vps := {}
	if tv.cockpit_3d != null:
		vps = {"PCD": c.pcd.get_parent(), "ESIS": tv.cockpit_3d.esis.get_parent()}
	for name in vps:
		RenderingServer.viewport_set_measure_render_time(vps[name].get_viewport_rid(), true)
	# The side views with the controls moved: the throttle in afterburner, the stick full right and pulled (the state
	# written each frame between the flight's write and the 3D cockpit's read, as _gauges).
	var src := GDScript.new()
	src.source_code = (
		"extends Node\nvar c: Control\nvar c3: Node3D\nvar on := false\n\nfunc _process(_d):\n"
		+ "\tif on:\n\t\tc.state.throttle = 1.0\n\t\tif c3 != null:\n"
		+ "\t\t\tc3.controls = {'stick_x': 1.0, 'stick_y': 1.0}\n"
	)
	src.reload()
	var forcer := Node.new()
	forcer.set_script(src)
	forcer.c = c
	forcer.c3 = tv.cockpit_3d
	forcer.process_priority = 5
	tv.add_child(forcer)
	for v in [
		["up", 0.0, 8.0],
		["nose_left", -30.0, -10.0],
		["nose_right", 30.0, -10.0],
		["down", 0.0, -20.0],
		["footwell", 0.0, -55.0],
		["left", -80.0, -30.0],
		["right", 80.0, -30.0],
		["left_moved", -80.0, -30.0],
		["right_moved", 80.0, -30.0],
		["back", 150.0, 0.0],
		["back_left", -150.0, -5.0],
		["rail", -105.0, -25.0]
	]:
		forcer.on = v[0].ends_with("_moved")
		tv.views.snap = Vector2(deg_to_rad(v[1]), deg_to_rad(v[2]))
		await _settle()
		await _shot("f35i_" + v[0], 0.0)
	forcer.queue_free()
	c.indicators[0] = true
	c.indicators[1] = true
	tv.gear_down = true
	tv.views.snap = Vector2(deg_to_rad(-20.0), deg_to_rad(-38.0))
	await _settle()
	await _shot("f35i_gear", 0.0)
	for name in vps:
		var rid: RID = vps[name].get_viewport_rid()
		print("GPU %-6s %.3f ms" % [name, RenderingServer.viewport_get_measured_render_time_gpu(rid)])
	tv.views.snap = null
	settings().f35i_slot = -1
	settings().jet_id = -1
