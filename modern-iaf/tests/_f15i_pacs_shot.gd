# Dev helper (not run by tools/test.sh): the HUD under TF FAIL (modern-iaf/docs/weapons.md §7.4) in a real render, the
# F-15I and the Sufa (with the LANTIRN navigation pod), automatic TF with the TF radar taken out of ON / RF SILENT.
# Pictures (SHOT_OUT), the cockpit's own view (crop the HUD out of them): f15i_hud, f15i_tf_fail, sufa_tf_fail.
#   flock ~/.cache/iaf-gpu-bench.lock tools/godot_window.sh IAF_DEFAULT_SETTINGS=1 SHOT_OUT=<dir> -- --log-file <t> \
#     --resolution 2970x2082 --path modern-iaf -s ../modern-iaf/tests/_f15i_pacs_shot.gd
# AFTER=1 adds the HUD control panel's pictures (hud_rej, hud_test, hud_backup, inst_*) and the jettison's (jett_*: the
# left MPD's pages, hud_trng).
# Take the AFTER=1 ones with JETS=none: a second mission in one run shifts the cockpit cut (main's bug).
extends "res://../tests/godot/base.gd"

var tv: Node
var dir := ""
var launcher: GDScript


func run() -> void:
	if DisplayServer.get_name() == "headless":
		check(false, "needs a window")
		return
	await require_data()
	launcher = load("res://flight/fly.gd")
	dir = OS.get_environment("SHOT_OUT")
	DirAccess.make_dir_recursive_absolute(dir)
	var s := settings()
	s.show_info = false
	s.invulnerable = true
	s.no_crashes = true
	s.mpd_frame = true
	s.language = "en"
	for jet in OS.get_environment("JETS").split(",", false) if OS.has_environment("JETS") else ["f15i", "f16i"]:
		await _jet(jet)
	if OS.has_environment("AFTER"):
		await _after()
	s.mpd_frame = false


func _jet(jet: String) -> void:
	var s := settings()
	s.sim_jet = jet
	var db: String = s.records_db()
	if jet == "f16i":
		IafPilotLog.set_loadout(db, s.pilot(), jet, '{"3": "mk-82", "7": "mk-82", "10": "lantirn-nav"}')
	var id := sim_mission("hatzerim_free" if jet == "f15i" else "ramon_range")
	if jet == "f15i":
		var fc := {"flight": 2, "area": "desert", "home": "Hatzerim", "seed": 7, "start_min": 600, "start": "air"}
		check(launcher.prepare_free(id, fc), "the Scramble air start")
		s.free_combat = fc
	else:
		s.free_combat = {}
		launcher.prepare(id)
	tv = await start_mission(id)
	s.mission_files_override = []
	IafPilotLog.set_loadout(db, s.pilot(), jet, "")
	if tv.get("addon") != null:
		tv.addon.rules = {}
		tv.addon.result = {"pass": true}
		tv.addon.ui.visible = false
	var st: Dictionary = tv.flight.state()
	var g = tv.terrain.height_at(st.position)
	var pos: Vector3 = st.position + Vector3(0, 400.0 + float(g if g != null else 0.0) - st.position.y, 0)
	tv.rig.position = pos
	var h := deg_to_rad(float(st.heading))
	tv.flight.start(
		s.own_dir(),
		tv.player.fm_section,
		pos,
		Vector3(0, 0, st.heading),
		Vector3(sin(h), 0, -cos(h)) * 230.0,
		airborne_flags()
	)
	tv.gear_down = false
	tv.throttle = 0.8
	tv.flight.set_no_crashes(true)
	tv.views.set_cockpit(tv.views.COCKPIT)
	tv.in_cockpit = true
	tv._apply_view()
	await ground_streamed(tv, 30000, 10)
	var nav = tv.weapons.nav
	if nav == null:
		check(false, "%s: the navigation pod" % jet)
		return
	if jet == "f15i":
		tv.cockpit_3d.clickable._system_put("nav_flir", 2.0, 0.0)
		tv.cockpit_3d.switches[nav.TF_RDR] = 2.0
	nav.power_at = -1.0e6  # warm
	await fly(tv, 3.0)
	if jet == "f15i":
		await _shot("f15i_hud")
	tv._command([242, 0, 0])  # automatic TF
	await fly(tv, 3.0)
	if jet == "f15i":
		tv.cockpit_3d.switches[nav.TF_RDR] = 1.0
	else:
		tv.cockpit_3d.switches[nav.RF] = 2.0
	await fly(tv, 1.0)
	check(String(nav.out.get("fly_up", "")) == "TF FAIL", "%s: TF FAIL (%s)" % [jet, nav.out])
	await _shot(("f15i" if jet == "f15i" else "sufa") + "_tf_fail")
	tv.queue_free()
	await frames(5)


## The frame (the cockpit's own view: the HUD draws in it alone), once the flashing legend is lit.
func _shot(tag: String) -> void:
	tv.cockpit.focal_3d = 0.0
	tv.views.snap = Vector2.ZERO
	await fly(tv, 0.3)
	# A fly-up's legend flashes: take the frame the HUD draws with it.
	var legend := String(tv.weapons.nav.out.get("fly_up", ""))
	var seen := legend == ""
	for k in 120:
		await process_frame
		for layer in ["field", "outer"] if not seen else []:
			seen = seen or legend in tv.cockpit.hud.real_hud().get(layer, [null, null, []])[2]
		if seen:
			break
	check(seen, "%s: %s drawn" % [tag, legend])
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(dir.path_join(tag + ".png"))
	print("SHOT ", tag, " nav ", tv.weapons.nav.out)


## The F-15I with tanks, bombs on the left CFT and missiles on the right and the rails: the jettison pages, TRNG and the
## HUD control panel.
func _after() -> void:
	var s := settings()
	s.sim_jet = "f15i"
	var db: String = s.records_db()
	var load_json := (
		'{"1": {"id": "python-5", "count": 2}, "9": {"id": "python-5", "count": 2}, "2": "tank-610",'
		+ ' "8": "tank-610", "5": "tank-610", "3": "gbu-31v3", "4": "gbu-31v3", "6": "aim-120", "7": "aim-120"}'
	)
	IafPilotLog.set_loadout(db, s.pilot(), "f15i", load_json)
	var id := sim_mission("hatzerim_free")
	var fc := {"flight": 2, "area": "desert", "home": "Hatzerim", "seed": 7, "start_min": 600, "start": "air"}
	check(launcher.prepare_free(id, fc), "the Scramble air start")
	s.free_combat = fc
	tv = await start_mission(id)
	s.mission_files_override = []
	IafPilotLog.set_loadout(db, s.pilot(), "f15i", "")
	tv.addon.rules = {}
	tv.addon.result = {"pass": true}
	tv.addon.ui.visible = false
	tv.gear_down = false
	tv.flight.set_no_crashes(true)
	tv.views.set_cockpit(tv.views.COCKPIT)
	tv.in_cockpit = true
	tv._apply_view()
	await ground_streamed(tv, 30000, 10)
	var c = tv.cockpit
	var w = tv.weapons
	tv._command([200, 0, 0])
	for k in 90:
		if c.up("mfd"):
			break
		await fly(tv, 1.0)
	w.master_arm = true
	await fly(tv, 3.0)
	c.mpd.show(0, "ARMT")
	await _screen("jett_armt")
	await _pbs([5, 6, 18, 10, 7, 20, 16, 4, 10, 6, 20, 16])  # programs 1 and 2, then program 1 entered anew
	await _screen("jett_cbt_entering")
	await _pbs([10])
	c.mpd.jett_knob(1)
	await _screen("jett_cbt_combat")
	c.mpd.jett_knob(2)
	await _pbs([15])
	await _screen("jett_aa")
	c.mpd.jett_knob(3)
	await _pbs([19, 18])
	await _screen("jett_ag")
	w.jett_button()
	await fly(tv, 1.0)
	await _screen("jett_ag_after")
	c.mpd.jett_knob(0)
	await _pbs([5, 10])
	await _screen("jett_trng")
	await _shot("f15i_hud_trng")
	await _pbs([10])
	c.mpd.hud_press(0)
	await _shot("f15i_hud_rej")
	c.mpd.hud_press(0)
	c.mpd.hud_press(3)
	await _shot("f15i_hud_test")
	c.mpd.hud_press(4)
	tv._command([305, 5, 0])  # INST
	await fly(tv, 0.5)
	await _shot("f15i_inst")
	for u in 3:
		await _screen("inst_%s" % ["mpd_l", "mpd_r", "mpcd"][u], u)
	tv.flight.set_switch("gnd_pwr_cc", 2)
	await fly(tv, 0.5)
	await _shot("f15i_hud_backup")
	c.mpd.show(0, "HUD")
	await _screen("repeater_stby")
	tv.queue_free()
	await frames(5)


## The left MPD's push buttons `list` (the TO's PBs, as mfd.gd numbers them).
func _pbs(list: Array) -> void:
	for pb in list:
		var osb: int = pb if pb >= 6 and pb <= 10 else (pb + 10 if pb <= 5 else (31 - pb if pb <= 15 else 21 - pb))
		tv.cockpit.mfds[0].press(osb)
		await frames(2)


## Display `u`'s own picture.
func _screen(tag: String, u := 0) -> void:
	await fly(tv, 0.2)
	await frames(10)
	var img: Image = tv.cockpit.mfds[u].get_viewport().get_texture().get_image()
	img.save_png(dir.path_join(tag + ".png"))
