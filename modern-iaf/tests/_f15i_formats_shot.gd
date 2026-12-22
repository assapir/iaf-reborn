# Dev helper (not run by tools/test.sh): the F-15I's ENG, OWS, BIT, VTRS, DTM and HUD repeater formats and MENU 1
# (docs/f15i.md §4.2) in a real render, the display frame on, after the developer's start at Hatzerim:
# SHOT_OUT/fmt_<format>_<display>.png, each display's own picture (its viewport), on the right MPD and the MPCD. The
# states shown: OWS with two stored conditions, BIT during AUTO, VTRS with two record options and STBY, RCD recording
# on ENG.
#   flock ~/.cache/iaf-gpu-bench.lock tools/godot_window.sh IAF_DEFAULT_SETTINGS=1 SHOT_OUT=<dir> -- --log-file <t> \
#     --resolution 1280x720 --path modern-iaf -s ../modern-iaf/tests/_f15i_formats_shot.gd
extends "res://../tests/godot/base.gd"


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
	check(load("res://flight/fly.gd").prepare(id), "hatzerim_free prepared")
	var tv: Node = await start_mission(id)
	s.mission_files_override = []
	var c: Control = tv.cockpit
	tv._command([200, 0, 0])  # the developer's start: the displays powered
	for k in 90:
		if c.up("mfd"):
			break
		await fly(tv, 1.0)
	# Two stored overloads (the OWS's 85 % excursions) at 40,000 lb, Mach 0.8, clean.
	for g in [1.0, 7.4, 8.9, 1.0, 7.9, 1.0]:
		c.mpd.ows_step(40000.0, 0.8, PackedInt32Array([0, 0, 0, 0, 0, 0, 0, 0, 0]), g)
	c.mpd.show(1, "BIT")
	c.mfds[1].f15.press(_osb(c, 20))  # AUTO
	c.mpd.show(2, "VTRS")
	for pb in [3, 12, 7]:
		c.mfds[2].f15.press(_osb(c, pb))
	await frames(10)
	_shot(c, dir, "bit", 1)
	_shot(c, dir, "vtrs", 2)
	for f in ["ENG", "OWS", "DTM", "HUD"]:
		for u in [1, 2]:
			c.mpd.show(u, f)
		if f == "ENG":
			c.mfds[1].f15.press(_osb(c, 13))  # RCD: the right MPD records
		if f == "DTM":
			c.mfds[1].f15.press(_osb(c, 1))
		await frames(10)
		for u in [1, 2]:
			_shot(c, dir, f.to_lower(), u)
	c.mpd.press(1, 11)
	await frames(5)
	_shot(c, dir, "menu1", 1)
	s.mpd_frame = false


func _shot(c: Control, dir: String, f: String, u: int) -> void:
	var img: Image = c.mfds[u].get_viewport().get_texture().get_image()
	img.save_png(dir.path_join("fmt_%s_%s.png" % [f, ["mpd_l", "mpd_r", "mpcd"][u]]))


func _osb(c: Control, pb: int) -> int:
	for osb in range(1, 21):
		if c.mfds[0].f15.pb_of(osb) == pb:
			return osb
	return 0
