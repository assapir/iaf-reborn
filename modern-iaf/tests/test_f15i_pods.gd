# The F-15I Ra'am's pods (docs/f15i.md §4.3; modern-iaf/docs/weapons.md §7.4), headless, its Scramble in the air:
# - the LANTIRN navigation pod built in (its definition's nav_pod, nav_pod.gd): the SENSOR panel's NAV FLIR
#   (OFF / STBY / ON: the pod's power and its FLIR; the picture on the HUD at ON), TF RDR (OFF and STBY silent, ON
#   radiating) and TF COUPLE (the ADV MODE key's: automatic TF), the TF format (f15/tf.gd: its state, PB19 the set
#   clearance), TF FAIL when TF RDR leaves ON under automatic TF;
# - the TGT IR format on the display frame (f15/tgt_ir.gd): the pod's video under it, its push buttons (zoom);
# - the EW suite (its definition's ews, jammer): an infrared launch warned by the MAW alone, on the TEWS format
#   (f15/tews.gd) with the CMDS's state; PB20 PRI / OPEN; the J key's jammer with its burn-through.
#   IAF_DEFAULT_SETTINGS=1 godot --headless --audio-driver Dummy --path modern-iaf \
#     -s ../modern-iaf/tests/test_f15i_pods.gd --log-file <temp>
extends "res://../tests/godot/base.gd"


class FakeMissile:
	extends RefCounted
	var p0: Vector3
	var v: Vector3
	var t0: float

	func position(now: float) -> Vector3:
		return p0 + v * (now - t0)

	func velocity(_now: float) -> Vector3:
		return v


func run() -> void:
	await require_data()
	var s := settings()
	s.language = "en"
	s.mpd_frame = true
	var fc := {"flight": 2, "area": "desert", "home": "Hatzerim", "seed": 7, "start": "air"}
	check(load("res://flight/fly.gd").prepare_free(sim_mission("hatzerim_free"), fc), "the Ra'am's Scramble")
	s.free_combat = fc
	change_scene_to_file("res://shared/terrain/terrain_view.tscn")
	var tv: Node = null
	while tv == null or tv.get("flight") == null or tv.waiting_for_ground or tv.get("addon") == null:
		await process_frame
		tv = current_scene
	await frames(2)
	tv.addon.rules = {}  # unscored
	var w = tv.weapons
	var c = tv.cockpit
	var nav = w.nav
	check(nav != null and nav.kind == 2 and nav.built_in, "the Ra'am's built-in LANTIRN navigation pod")
	var ctl = tv.cockpit_3d.clickable if tv.get("cockpit_3d") != null else null
	if nav == null or ctl == null:
		check(false, "the pod and the 3D cockpit's controls")
		s.mpd_frame = false
		return
	await _nav(tv, nav, ctl)
	await _tgt_ir(tv, w, c)
	await _ew(tv, w, c)
	s.mpd_frame = false
	tv.queue_free()
	await frames(3)


func _nav(tv: Node, nav, ctl) -> void:
	var sw: Dictionary = tv.cockpit_3d.switches
	# NAV FLIR ON: powered, the FLIR operating; warm, its picture on the HUD.
	ctl._system_put("nav_flir", 2.0, 0.0)
	nav.power_at = -1.0e6
	await frames(5)
	check(tv.flight.start_on("l_hdpt") and not nav.flir_stby, "NAV FLIR ON: the pod powered, its FLIR operating")
	check(ctl._system_state(tv, "nav_flir", 0.0) == 2.0, "the switch shows ON")
	check(nav.flir_state() == 3, "warm: the FLIR operating (%d)" % nav.flir_state())
	check(not tv.cockpit.nav.is_empty(), "the cockpit has the pod's state")
	check(nav.picture_on() and nav._picture != null and nav._picture.visible, "the FLIR's picture on the HUD")
	check(tv.ir_camera != null and tv.ir_camera.environment == tv._ir_env, "it is the infrared picture of the view")
	# Its camera sees the glass's part of the view: a point ahead falls on the same place of the screen in both.
	var small: Vector2i = root.size
	root.size = Vector2i(1600, 900)  # the headless window is a few pixels
	await frames(4)
	var main: Camera3D = tv.get_viewport().get_camera_3d()
	var ahead: Vector3 = main.global_transform * Vector3(40.0, -60.0, -1000.0)
	var on_main: Vector2 = main.unproject_position(ahead) / tv.get_viewport().get_visible_rect().size
	var on_ir: Vector2 = tv.ir_camera.unproject_position(ahead) / Vector2(tv.ir_viewport.size)
	on_ir = nav.region.position + on_ir * nav.region.size
	check(on_main.distance_to(on_ir) < 0.003, "the picture lies over the view (%s, %s)" % [on_main, on_ir])
	root.size = small
	await frames(4)
	check(
		(
			"VISIBLE_LIGHT = 0x%xu" % tv.NightLights.LAYER
			in FileAccess.get_file_as_string("res://shared/terrain/heat.gdshaderinc")
		),
		"the shaders' layer is the lamps'"
	)
	# STBY: the FLIR at standby; OFF: no power.
	ctl._system_put("nav_flir", 1.0, 2.0)
	await frames(3)
	check(nav.flir_stby and nav.flir_state() == 2, "NAV FLIR STBY: the FLIR at standby")
	ctl._system_put("nav_flir", 0.0, 1.0)
	await frames(5)
	check(not tv.flight.start_on("l_hdpt") and nav.flir_state() == 0, "NAV FLIR OFF: no power")
	check(ctl._system_state(tv, "nav_flir", 1.0) == 0.0, "the switch shows OFF")
	ctl._system_put("nav_flir", 1.0, 0.0)
	var t0: float = tv._sim_time
	while not tv.cockpit.up("l_hdpt") and tv._sim_time - t0 < 60.0:
		await fly(tv, 1.0)  # the pod's power after its warm-up (start.rs warmup_s)
	nav.power_at = -1.0e6
	# TF RDR at OFF: the TFR silent; ON: it works; TF COUPLE (the ADV MODE key's): automatic TF.
	sw[nav.TF_RDR] = 0.0
	await frames(3)
	check(nav.rf_pos() == 2 and not nav.out.get("operating", true), "TF RDR OFF: silent (%s)" % [nav.out])
	check(not nav.obst_tracks(), "silent: no turn obstacle tracks")
	sw[nav.TF_RDR] = 2.0
	check(nav.obst_tracks(), "TF RDR ON: the turn obstacle tracks")
	tv._command([242, 0, 0])
	await frames(5)
	check(nav.adv_on() and float(sw.get(nav.TF_COUPLE, 0.0)) == 1.0, "the ADV MODE key sets TF COUPLE")
	check(nav.out.get("operating", false) and nav.out.get("active", false), "TF RDR ON, coupled: active TF")
	# The TF format on the left MPD: the state, PB19 the next set clearance.
	var m = tv.cockpit.mfds[0]
	tv.cockpit.mpd.show(0, "TF")
	m.queue_redraw()
	await frames(3)
	check(String(m.f15.shown.get("tf", {}).get("state", "")) == "ATF ACTIVE", "TF: ATF ACTIVE (%s)" % [m.f15.shown])
	var scp := int(tv.cockpit.nav.get("scp_ft", 0))
	m.press(2)  # PB19
	await frames(3)
	check(int(tv.cockpit.nav.get("scp_ft", 0)) != scp, "PB19: the next set clearance (%d)" % scp)
	# TF RDR to STBY under automatic TF: TF FAIL.
	sw[nav.TF_RDR] = 1.0
	await frames(5)
	check(String(nav.out.get("fly_up", "")) == "TF FAIL", "TF RDR STBY under automatic TF: TF FAIL (%s)" % [nav.out])
	check(nav.hud_tf() != null, "TF FAIL reaches the HUD")
	# The frame the HUD draws, over a second: the legend flashes.
	var on := 0
	var frames_n := 0
	var until := float(tv.cockpit.state.get("time", 0.0)) + 1.0
	while float(tv.cockpit.state.get("time", 0.0)) < until:
		await frames(1)
		frames_n += 1
		var drawn: Dictionary = tv.cockpit.hud.real_hud()
		for layer in ["field", "outer"]:
			on += int("TF FAIL" in drawn.get(layer, [null, null, []])[2])
	check(on > 0 and on < frames_n, "TF FAIL flashes on the drawn HUD (%d of %d frames)" % [on, frames_n])
	sw[nav.TF_RDR] = 0.0
	tv._command([242, 0, 0])
	await frames(3)


func _tgt_ir(tv: Node, w, c) -> void:
	var m = c.mfds[1]
	c.mpd.show(1, "TGT_IR")
	w._eo_start(2)  # the pod's FLIR (eo_sensor.gd FLIR), as the A/G master mode starts it
	m.queue_redraw()
	await frames(5)
	check(tv._f15_video(m), "the right MPD shows a video format: the pod's picture renders")
	# The infrared picture is the surfaces' heat (terrain_view.gd _sensor_look): the same camera without the visible
	# light by night and by day, the heat by the hour; the television sees the lit scene.
	var layer: int = tv.NightLights.LAYER
	var clock: float = tv.runtime.misc.get("0x460", 0.0)
	var pass_mat: ShaderMaterial = tv.eo_video.get_child(0).material
	var heat := []
	for h in [22.0, 12.0]:
		tv.runtime.misc["0x460"] = h * 3600.0 - tv.runtime.now
		tv._tod_t = -INF
		await frames(3)
		var env: Environment = tv.eo_camera.environment
		check(
			(
				env != null
				and env.background_mode == Environment.BG_SKY
				and env.sky.sky_material.shader.resource_path.ends_with("ir_sky.gdshader")
				and not env.glow_enabled
			),
			"%d:00: the pod's picture has a cold sky, no glow" % h
		)
		check(
			env.fog_mode == Environment.FOG_MODE_DEPTH and env.fog_depth_end <= tv.IR_RANGE.y,
			"%d:00: the far ground fades into the horizon by %.0f km" % [h, env.fog_depth_end / 1000.0]
		)
		check(tv.eo_camera.cull_mask & layer == 0, "%d:00: the pod sees no visible light" % h)
		heat.append(pass_mat.get_shader_parameter("day"))
	check(heat[0] < 0.1 and heat[1] > 0.9, "the ground's heat: the night's, the midday's (%s)" % [heat])
	check(tv.get_node("Sun").layers == layer, "the sun is visible light")
	check(tv.get_viewport().get_camera_3d().cull_mask & layer != 0, "the main view sees it")
	# The water around the camera for it (render_options.gd _update_ir_water): the Dead Sea is water, the
	# bluish land in the Jordan valley is not.
	var ro = tv.RenderOptions
	check(ro._irw_shown, "the infrared's water raster is made")
	if ro._irw_shown:
		var img: Image = ro._irw_tex.get_image()
		var nw: Vector2 = tv.terrain.shader_origin() + ro._irw_centre * Vector2(1, -1)
		nw += Vector2(-0.5, 0.5) * ro.IRW_N * ro.IRW_CELL
		for q in [[736423.0, 3492241.0, true], [733312.0, 3522432.0, false]]:
			var px := Vector2i(int((q[0] - nw.x) / ro.IRW_CELL), int((nw.y - q[1]) / ro.IRW_CELL))
			var inside := Rect2i(0, 0, ro.IRW_N, ro.IRW_N).has_point(px)
			check(inside and (img.get_pixelv(px).r > 0.5) == q[2], "water %s at %d, %d" % [q[2], q[0], q[1]])
	w.tgp_video = 2
	await frames(3)
	check(
		(
			tv.eo_camera.cull_mask & layer != 0
			and tv.eo_camera.attributes == null
			and tv.eo_camera.environment != tv._ir_env
		),
		"the television: the lit scene"
	)
	w.tgp_video = 0
	tv.runtime.misc["0x460"] = clock
	tv._tod_t = -INF
	await frames(3)
	var shown: Dictionary = m.f15.shown.get("tgt_ir", {})
	check(not shown.is_empty(), "the TGT IR format drawn (%s)" % [m.f15.shown.keys()])
	var z := int(shown.get("zoom", 0))
	m.press(2)  # PB19: zoom in
	m.queue_redraw()
	await frames(5)
	check(int(m.f15.shown.get("tgt_ir", {}).get("zoom", 0)) == z + 1, "PB19 zooms in (%d -> %s)" % [z, m.f15.shown])
	# PB17: WHOT, BHOT, the television and back; the shared video pass takes the mode.
	for v in [1, 2, 0]:
		m.press(4)
		await frames(3)
		check(int(pass_mat.get_shader_parameter("video")) == v, "PB17: the pod's picture %d" % v)
	# CZ slaves the pod to the SPI; a slew takes it off; lasing, the HUD's target is the pod's point.
	w.select_ag()
	await fly(tv, 0.5)
	check(w.hud_mode >= 4, "A/G (%d)" % w.hud_mode)
	w._eo_start(2)
	# The navigation FLIR's picture on the HUD, the TGT IR commanded: the cursor keys are the pod's, not snap-look.
	tv.cockpit_3d.clickable._system_put("nav_flir", 2.0, 1.0)
	w.nav.power_at = -1.0e6
	c.mpd.show(1, "TGT_IR")
	c.dms(4)
	c.dms(3)
	await frames(3)
	check(w.nav.picture_on() and c.soi_format() == "TGP", "the picture on, TGT IR commanded (%s)" % c.soi_format())
	m.press(11)  # PB1: CZ
	await fly(tv, 0.5)
	check(w.tgp_slaved, "CZ: the pod on the SPI")
	w.eo_pan(100, 0)
	await fly(tv, 0.5)
	w.eo_pan(0, 0)
	w.mfd_event(0x6a)
	await fly(tv, 0.5)
	var at = c.eo.get("tgp_at")
	check(
		not w.tgp_slaved and w.eo.laser and at != null, "slewed and lasing: %s %s %s" % [w.hud_mode, w.eo_on_ground, at]
	)
	m.queue_redraw()
	await frames(3)
	var word := String(m.f15.shown.get("tgt_ir", {}).get("track", ""))
	check(word in ["AREA", "POINT", "INR"] and word == String(c.eo.track_mode), "TGT IR: the track word (%s)" % word)
	if at != null:
		var target: Dictionary = c.hud._real_in.get("target", {})
		var hud_at: Vector2 = target.get("at") if target.get("at") != null else Vector2.INF
		var pod_px: Vector2 = c.hud._hud_point(at, true)
		check(hud_at.distance_to(pod_px) < 2.0, "the HUD's target is the pod's point (%s %s)" % [hud_at, pod_px])
	w.mfd_event(0x6a)


func _ew(tv: Node, w, c) -> void:
	check(w.ews != null and w.ews.maw and w.ews.aiff, "the EW suite with the MAW and the AIFF")
	check(w.ecm_fitted, "the jammer fitted")
	if w.ews == null:
		return
	# An infrared missile from 8 km ahead, launched by another aircraft: the RWR does not hear it, the MAW warns.
	var from: Dictionary = {}
	for u in w._units():
		if int(u.klass) in w.ews.AIRCRAFT and String(u.key) != String(w._me().get("key", "")):
			from = u
			break
	check(not from.is_empty(), "another aircraft to launch")
	var o: Dictionary = w.own()
	var m := FakeMissile.new()
	m.p0 = o.pos + o.fwd * 8000.0
	m.v = -o.fwd * 700.0
	m.t0 = w.now
	var rec := {"id": 9103, "pos": m.p0, "decoy": false, "m": m, "weapon": 570, "launcher": int(from.get("klass", 2))}
	w.rwr.launch(String(from.get("key", "")), rec)
	await fly(tv, 0.3)
	var wn: Array = c.ews.get("maw", [])
	check(not w.rwr.any_launch() and wn.size() == 1, "an infrared launch: the MAW warns, the RWR is silent (%s)" % [wn])
	# The TEWS format on the right MPD: the warning, the CMDS's line; PB20 OPEN.
	var mp = c.mfds[1]
	c.mpd.show(1, "TEWS")
	mp.queue_redraw()
	await frames(3)
	var shown: Dictionary = mp.f15.shown.get("twd", {})
	check(shown.get("maw", []).size() == 1, "TEWS: the MAW's M and its class (%s)" % [shown])
	check(int(shown.get("count", 0)) == shown.get("labels", []).size() + 1, "TEWS: the warning counts as a threat")
	# PB16: the CMDS's programs page, PB1 BQ, PB18 a step up: what the CMS runs; PB16 again: the threats.
	mp.press(5)
	mp.press(11)
	var bq := int(w.ews.cmds_state().programs[int(w.ews.cmds_state().program) - 1][0])
	mp.press(3)
	mp.queue_redraw()
	await frames(3)
	var page: Dictionary = mp.f15.shown.get("cmds_page", {})
	check(not page.is_empty() and page.rows[0][0] == str(bq + 1), "TEWS PB16: the program set (%s)" % [page])
	mp.press(4)
	mp.press(5)
	check(not w.ews.cmds_state().page.on, "PB16 again: the threats")
	var open: bool = w.ews.twd_state().open
	mp.press(1)  # PB20: mfd.gd's button 1, the top row's left one
	check(w.ews.twd_state().open != open, "PB20: PRI / OPEN")
	w.rwr.missile_end(String(from.get("key", "")), {"id": 9103, "m": m})
	await fly(tv, 0.3)
	check(c.ews.get("maw", []).is_empty(), "the missile gone, no warning")
	# The TEWS knob: the threat tones' volume.
	tv.cockpit_3d.clickable._system_put("threat_vol", 0.25, 0.5)
	check(is_equal_approx(w.rwr.threat_volume, 0.25), "the TEWS knob sets the threat tones' volume")
	# The jammer: J on, its burn-through the definition's.
	tv._command([70, 0, 0])
	await frames(3)
	check(not w.ecm_on(), "J with the EWWS off: refused")
	w.ews.ewws_enable(true)
	w.ewws_nctr_activate()
	tv._command([70, 0, 0])
	await frames(3)
	check(w.ecm_on() and is_equal_approx(w.jam_share(), 0.3), "J: the jammer on, burn-through 0.3 (%s)" % w.jam_share())
	tv._command([70, 0, 0])
	await frames(3)
	check(not w.ecm_on() and w.jam_share() == 0.0, "J again: off")
	tv._command([70, 0, 0])
	await frames(3)
	w.ewws_nctr_activate()
	await frames(3)
	check(not w.ecm_on() and not tv.cockpit.indicators[6], "the EWWS deactivated: the jammer and its lamp go off")
