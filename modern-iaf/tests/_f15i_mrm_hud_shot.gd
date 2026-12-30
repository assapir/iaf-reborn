# Dev helper (not run by tools/test.sh): the F-15I's HUD window 19, the MRM time to go (modern-iaf/docs/weapons.md §10),
# in a real render: the Ra'am's Scramble air start at Hatzerim with a pair and AIM-7Ms on the CFTs, the player put
# 15 km behind its wingman, the wingman locked in STT, the AIM-7M selected (MRM). Pictures (SHOT_OUT):
# f15i_mrm_pre_hud.png before the launch (the predicted time of flight, steady), f15i_mrm_post_hud.png 2 s after it
# (the count, taken in the flash's lit half).
#   flock ~/.cache/iaf-gpu-bench.lock tools/godot_window.sh IAF_DEFAULT_SETTINGS=1 SHOT_OUT=<dir> -- --log-file <t> \
#     --resolution 1920x1080 --path modern-iaf -s ../modern-iaf/tests/_f15i_mrm_hud_shot.gd
extends "res://../tests/godot/base.gd"

const LOAD := '{"3": "aim-7m", "4": "aim-7m", "6": "aim-7m", "7": "aim-7m"}'
## The HUD seen from the pilot's eye: yaw, pitch (°), field of view (0: the cockpit's own).
const HUD_VIEW := [0.0, 0.0, 0.0]

var tv: Node


func _press(k: Key, shift := false) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = k
		e.physical_keycode = k
		e.shift_pressed = shift
		e.pressed = down
		tv._unhandled_input(e)


func run() -> void:
	if DisplayServer.get_name() == "headless":
		check(false, "needs a window")
		return
	await require_data()
	var s := settings()
	s.show_info = false
	s.sim_jet = "f15i"
	s.invulnerable = true
	var dir := OS.get_environment("SHOT_OUT")
	DirAccess.make_dir_recursive_absolute(dir)
	var db: String = s.records_db()
	IafPilotLog.set_loadout(db, s.pilot(), "f15i", LOAD)
	var id := sim_mission("hatzerim_free")
	var fc := {
		"flight": 2,
		"area": "desert",
		"home": "Hatzerim",
		"seed": 7,
		"start_min": 600,
		"year": 2026,
		"start_day": 300,
		"start": "air"
	}
	check(load("res://flight/fly.gd").prepare_free(id, fc), "the Ra'am's Scramble air start")
	s.free_combat = fc
	tv = await start_mission(id)
	s.mission_files_override = []
	IafPilotLog.set_loadout(db, s.pilot(), "f15i", "")
	tv.addon.rules = {}
	tv.addon.result = {"pass": true}
	tv.addon.ui.visible = false
	await ground_streamed(tv, 30000, 10)
	var w = tv.weapons
	var me: Vector3 = tv.flight.state().position
	var wing = null
	for p in tv.ai.pilots:
		var st: Dictionary = p.state()
		if (
			st.position.distance_to(me) > 30.0
			and (wing == null or st.position.distance_to(me) < wing.state().position.distance_to(me))
		):
			wing = p
	if wing == null:
		check(false, "the wingman")
		return
	_press(KEY_A, true)  # master arm
	await fly(tv, 0.2)
	for k in 6:
		if w.stores.current_type() == 610:
			break
		_press(KEY_BRACKETRIGHT)
		await fly(tv, 0.2)
	check(w.stores.current_type() == 610, "the AIM-7M selected (%s)" % w.stores.current_name())
	w.hud_mode = 2  # MRM, as test_sim_raam_aim7.gd
	if int(w.radar.mode) < 2:
		tv.cockpit.on_radar_event.call(0x2c)
	var key := ""
	for k in 8:
		var st: Dictionary = wing.state()
		var pos: Vector3 = st.position - st.velocity.normalized() * 15000.0
		tv.flight.start(
			s.own_dir(), tv.player.fm_section, pos, Vector3(0, 0, st.heading), st.velocity, airborne_flags()
		)
		tv.gear_down = false
		await fly(tv, 2.0)
		for ct in w.radar.contacts:
			key = String(ct.key)
		if key != "" and w.radar.lock_key(key):
			w.radar.lock_stt()
			break
	check(not w.radar.locked().is_empty(), "the wingman locked")
	await fly(tv, 1.0)
	print("PRE tof ", w.get("mrm_tof"), " dlz ", w.s348, " dist ", w.radar.locked().get("dist"))
	await _shot(dir, "pre", func(): return true)
	w._release_missile()
	print("LAUNCH mode ", w.hud_mode, " missiles ", w.missiles.size(), " semi ", w.semi_active.size())
	await fly(tv, 2.0)
	print("POST ", w.msl_cues())
	await _shot(dir, "post", func(): return fmod(float(tv.cockpit.state.get("time", 0.0)) * 4.0, 2.0) < 1.0)


## The HUD view, saved once `lit` holds (the flashing count's lit half).
func _shot(dir: String, tag: String, lit: Callable) -> void:
	var cp = tv.cockpit
	cp.focal_3d = cp.get_viewport_rect().size.x / 2.0 / tan(deg_to_rad(HUD_VIEW[2]) / 2.0) if HUD_VIEW[2] > 0.0 else 0.0
	tv.views.snap = Vector2(deg_to_rad(HUD_VIEW[0]), deg_to_rad(HUD_VIEW[1]))
	await fly(tv, 0.3)
	for k in 30:
		if lit.call():
			break
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(dir.path_join("f15i_mrm_%s_hud.png" % tag))
	print("POWER ", tv.cockpit.power, " glass ", tv.cockpit.hud_on_glass, " mode ", tv.weapons.hud_mode)
	print("SHOT ", tag, " hud ", tv.cockpit.weapons.get("mrm_tgo"), " ", tv.cockpit.weapons.get("mrm_tof"))
