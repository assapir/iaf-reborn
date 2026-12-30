# Dev helper (not run by tools/test.sh): the F-15I's A/G delivery modes (docs/f15i.md §4.3, §4.5), in a real render, the
# Ra'am's Scramble air start with GBU-31(V)3s and GBU-28s in a 15° dive. Pictures (SHOT_OUT): menu2 (the UFC's MENU 2
# glass), hud_gps, hud_laser, hud_gun (the cockpit's own view). AFTER=1 adds dlvry (the A/G DLVRY submenu), hud_auto,
# hud_direct and hud_manual.
#   flock ~/.cache/iaf-gpu-bench.lock tools/godot_window.sh IAF_DEFAULT_SETTINGS=1 SHOT_OUT=<dir> -- --log-file <t> \
#     --resolution 1485x1041 --path modern-iaf -s ../modern-iaf/tests/_f15i_dlvry_shot.gd
extends "res://../tests/godot/base.gd"

var tv: Node
var dir := ""


func run() -> void:
	if DisplayServer.get_name() == "headless":
		check(false, "needs a window")
		return
	await require_data()
	var s := settings()
	s.show_info = false
	s.sim_jet = "f15i"
	s.invulnerable = true
	s.no_crashes = true
	s.mpd_frame = true
	s.language = "en"
	dir = OS.get_environment("SHOT_OUT")
	DirAccess.make_dir_recursive_absolute(dir)
	var db: String = s.records_db()
	IafPilotLog.set_loadout(db, s.pilot(), "f15i", '{"3": "gbu-31v3", "4": "gbu-31v3", "5": "gbu-28"}')
	var id := sim_mission("hatzerim_free")
	var fc := {"flight": 2, "area": "desert", "home": "Hatzerim", "seed": 7, "start_min": 600, "start": "air"}
	check(load("res://flight/fly.gd").prepare_free(id, fc), "the Scramble air start")
	s.free_combat = fc
	tv = await start_mission(id)
	s.mission_files_override = []
	IafPilotLog.set_loadout(db, s.pilot(), "f15i", "")
	tv.addon.rules = {}
	tv.addon.result = {"pass": true}
	tv.addon.ui.visible = false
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
	var start: Dictionary = tv.flight.state()
	for k in 2:
		tv._command([250, 12, 0])  # MENU: MENU 1, then MENU 2
		await fly(tv, 0.3)
	await _ufc("menu2")
	await _hud(start, "BLU109", "hud_gps")
	await _hud(start, "GBU-28", "hud_laser")
	await _hud(start, "", "hud_gun")
	if OS.has_environment("AFTER"):
		tv._command([250, 32, 0])  # PB2: the A/G DLVRY submenu
		for key in [1, 5, 0]:  # 150 in the scratchpad
			tv._command([250, key, 0])
		tv._command([250, 32, 0])  # HUD RET
		await fly(tv, 0.3)
		await _ufc("dlvry")
		for m in [["hud_auto", 39], ["hud_direct", 38], ["hud_manual", 37]]:
			tv._command([250, int(m[1]), 0])
			await _hud(start, "GBU-28", m[0])
	s.mpd_frame = false


## The UFC glass's own picture.
func _ufc(tag: String) -> void:
	await frames(10)
	(tv.cockpit_3d._ufc[1] as SubViewport).get_texture().get_image().save_png(dir.path_join(tag + ".png"))
	print("SHOT ", tag, " ", tv.cockpit.ufc15_lines())


## The HUD with the store whose name starts with `store` ("": the A-G gun), level at 150 m over the ground.
func _hud(start: Dictionary, store: String, tag: String) -> void:
	var w = tv.weapons
	for k in 8:
		if w.hud_mode >= 4 and (w.hud_mode == 4 if store == "" else w.stores.current_name().begins_with(store)):
			break
		w.select_ag()
		await fly(tv, 0.2)
	var g = tv.terrain.height_at(start.position)
	var pos: Vector3 = start.position
	pos.y = 150.0 + float(g if g != null else 0.0)
	var h := deg_to_rad(float(start.heading))
	tv.rig.position = pos
	tv.flight.start(
		settings().own_dir(),
		tv.player.fm_section,
		pos,
		Vector3(0, 0, start.heading),
		Vector3(sin(h), 0, -cos(h)) * 230.0,
		airborne_flags()
	)
	tv.gear_down = false
	tv.flight.set_no_crashes(true)
	tv.cockpit.focal_3d = 0.0
	tv.views.snap = Vector2.ZERO
	await fly(tv, 0.6)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(dir.path_join(tag + ".png"))
	print(
		"SHOT ", tag, " mode ", w.hud_mode, " store ", w.stores.current_name(), " ag ", tv.cockpit.weapons.get("ag", {})
	)
