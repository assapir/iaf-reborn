# Dev helper (not run by tools/test.sh): the F-15I's ARMT format (modern-iaf/docs/weapons.md §10) on its displays in a
# real render, with the display frame on (Settings.mpd_frame) and a stored load: SHOT_OUT/armt_<display>_<load>.png,
# each display's own picture (its viewport) after the developer's start, the ARMT format on all three displays.
# Loads: "strike" (two Python 5 on each wing pylon's rails, the 610 US gal tanks on the wings, four GBU-31(V)3 on the
# CFTs; the penetrators selected) and "hunt" (eight GBU-39 on the CFTs' front stations, AIM-120 on the rear ones, the
# centreline tank; the AIM-120 selected).
#   flock ~/.cache/iaf-gpu-bench.lock tools/godot_window.sh IAF_DEFAULT_SETTINGS=1 SHOT_OUT=<dir> -- --log-file <t> \
#     --resolution 1280x720 --path modern-iaf -s ../modern-iaf/tests/_f15i_armt_shot.gd
extends "res://../tests/godot/base.gd"

const LOADS := {
	"strike":
	[
		(
			'{"1": {"id": "python-5", "count": 2}, "9": {"id": "python-5", "count": 2}, "2": "tank-610",'
			+ ' "8": "tank-610", "3": "gbu-31v3", "4": "gbu-31v3", "6": "gbu-31v3", "7": "gbu-31v3"}'
		),
		"BLU109"
	],
	"hunt":
	[
		(
			'{"1": {"id": "python-5", "count": 2}, "9": {"id": "python-5", "count": 2}, "5": "tank-610",'
			+ ' "3": "aim-120", "7": "aim-120", "4": {"id": "gbu-39", "count": 4}, "6": {"id": "gbu-39", "count": 4}}'
		),
		"AIM-120"
	],
}


func run() -> void:
	if DisplayServer.get_name() == "headless":
		check(false, "needs a window")
		return
	await require_data()
	var s := settings()
	var dir := OS.get_environment("SHOT_OUT")
	check(dir != "", "SHOT_OUT is set")
	DirAccess.make_dir_recursive_absolute(dir)
	var list: Dictionary = s.load_json(s.converted(s.missions_folder().path_join("missionlist.json")))
	var id := -1
	for k in list:
		if str(list[k][0]) == "hatzerim_free":
			id = int(k)
	s.mpd_frame = true
	for name in LOADS:
		IafPilotLog.set_loadout(s.records_db(), s.pilot(), "f15i", LOADS[name][0])
		check(load("res://flight/fly.gd").prepare(id), "hatzerim_free prepared")
		var tv: Node = await start_mission(id)
		s.mission_files_override = []
		var c: Control = tv.cockpit
		tv._command([200, 0, 0])  # the developer's start: the displays powered
		for k in 90:
			if c.up("mfd"):
				break
			await fly(tv, 1.0)
		var w = tv.weapons
		w.master_arm = true
		for i in 10:
			if w.stores.name_of(w.stores.cur) == LOADS[name][1]:
				break
			w.stores.cycle(1 if LOADS[name][1] == "AIM-120" else 2)
		for u in 3:
			c.mpd.show(u, "ARMT")
		await frames(10)
		for u in 3:
			var img: Image = c.mfds[u].get_viewport().get_texture().get_image()
			img.save_png(dir.path_join("armt_%s_%s.png" % [["mpd_l", "mpd_r", "mpcd"][u], name]))
		tv.queue_free()
		await frames(5)
	IafPilotLog.set_loadout(s.records_db(), s.pilot(), "f15i", "")
	s.mpd_frame = false
