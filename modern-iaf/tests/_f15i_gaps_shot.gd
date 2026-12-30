# Dev helper (not run by tools/test.sh): the F-15I's HUD in the short-range missile mode (docs/f15i.md §4.1 "The HUD",
# §4.5 DATA 2), in a real render: the Ra'am's Scramble air start at Hatzerim with AIM-9Ls on the wing pylons' rails,
# master arm on, the IR missile selected (SRM: the gun cross, the waterline symbol and the caged seeker's circle), a
# second steerpoint with a time over it 15 minutes on and DATA 2's CG selected (the HUD's CG under the AoA). Picture
# (SHOT_OUT): f15i_srm_hud.png, the HUD from the pilot's eye. SHOT_MISSILE=python-5: the
# Python 5 on the rails instead.
#   flock ~/.cache/iaf-gpu-bench.lock tools/godot_window.sh IAF_DEFAULT_SETTINGS=1 SHOT_OUT=<dir> -- --log-file <t> \
#     --resolution 1920x1080 --path modern-iaf -s ../modern-iaf/tests/_f15i_gaps_shot.gd
extends "res://../tests/godot/base.gd"

## The wing rails' missile (SHOT_MISSILE: aim-9l, else python-5).
const LOAD := '{"1": "%s", "9": "%s"}'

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
	var msl := OS.get_environment("SHOT_MISSILE") if OS.get_environment("SHOT_MISSILE") != "" else "aim-9l"
	IafPilotLog.set_loadout(db, s.pilot(), "f15i", LOAD % [msl, msl])
	var id := sim_mission("hatzerim_free")
	var fc := {
		"flight": 1,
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
	_press(KEY_A, true)  # master arm
	await fly(tv, 0.2)
	for k in 8:  # the IR missile selected
		if w.stores.current_name() in ["AIM-9L", "PYTH-5"]:
			break
		_press(KEY_BRACKETRIGHT)
		await fly(tv, 0.2)
	w.hud_mode = 1  # SRM
	print("SRM ", w.stores.current_name())
	# A second steerpoint with a time over it, then DATA (DATA 2) and PB4 (CG).
	var cp = tv.cockpit
	if not cp.waypoints.is_empty():  # a second point 60 km on from the first, its time over it 15 minutes on
		var p2: Dictionary = cp.waypoints[-1].duplicate()
		p2.world = Vector2(p2.world) + Vector2(0.0, 60000.0)
		p2.number = cp.waypoints.size() + 1
		p2.tos = float(cp.state.get("tod", 0.0)) + 900.0
		cp.waypoints.append(p2)
	for k in [18, 34]:
		cp.ufc_press(k)
	await fly(tv, 0.5)
	print("UFC ", cp.ufc_state.get("f15_page"), " cg ", cp.ufc_state.get("f15_cg"), " waypoints ", cp.waypoints.size())
	tv.views.snap = Vector2.ZERO
	await fly(tv, 0.3)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(dir.path_join("f15i_srm_hud.png"))
	print("SHOT seeker ", w.seeker.symbol, " hud mode ", w.hud_mode)
