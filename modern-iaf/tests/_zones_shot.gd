# Dev helper (not run by tools/test.sh): real-render pictures of a raid's interception zone in the cockpit
# (modern-iaf/docs/campaign-plan.md §16.7): the jet 4 km up inside an Arrow zone of 30 km set as raid.gd sets it
# (cockpit.raid_zone), the Graphics preset "Everything on", 1920 wide. The F-35I (default) on the Nevatim range:
# zones_f35i_tsd.png (portal 0's TSD-1), zones_f35i_cni.png (its CNI with the DED's lines), zones_f35i_pcd.png (the
# whole display); SHOT_JET=f16i the Sufa on Ramon's range: zones_f16i_cockpit.png (the cockpit view),
# zones_f16i_hsd.png (the right MFD's HSD), zones_f16i_ded.png (the DED's screen). A real render, one at a time:
#   flock ~/.cache/iaf-gpu-bench.lock tools/godot_window.sh IAF_DEFAULT_SETTINGS=1 SHOT_DIR=<dir> [SHOT_JET=f16i] -- \
#     --resolution 1920x1080 --path modern-iaf -s ../modern-iaf/tests/_zones_shot.gd --log-file <temp>
extends "res://../tests/godot/base.gd"

var dir := ""
var tv: Node


func _png(img: Image, name: String) -> void:
	img.convert(Image.FORMAT_RGB8)
	if img.get_width() != 1920:
		img.resize(1920, int(1920.0 * img.get_height() / img.get_width()), Image.INTERPOLATE_LANCZOS)
	img.save_png(dir.path_join(name + ".png"))
	print("shot ", name)


func run() -> void:
	if DisplayServer.get_name() == "headless":
		check(false, "needs a window")
		return
	await require_data()
	dir = OS.get_environment("SHOT_DIR")
	DirAccess.make_dir_recursive_absolute(dir)
	var jet := "f16i" if OS.get_environment("SHOT_JET") == "f16i" else "f35i"
	var s := settings()
	var p: Dictionary = load("res://shared/util/pref_choices.gd").preset("everything")
	for k in p:
		s.set(k, p[k])
	s.show_info = false
	s.sim_jet = jet
	var id := sim_mission("nevatim_range" if jet == "f35i" else "ramon_range")
	load("res://flight/fly.gd").prepare(id)
	tv = await start_mission(id)
	s.mission_files_override = []
	tv.addon.out_dir = OS.get_temp_dir().path_join("zones-shot-%d" % OS.get_process_id())
	tv.addon.result = {"pass": true}
	var st0: Dictionary = tv.flight.state()
	var pos: Vector3 = st0.position + Vector3(0, 4000.0, 0)
	tv.rig.position = pos
	tv.flight.start(
		s.own_dir(), tv.player.fm_section, pos, Vector3(0, 0, st0.heading), st0.forward * 220.0, airborne_flags()
	)
	tv.gear_down = false
	tv.throttle = 0.75
	tv.views.set_cockpit(tv.views.COCKPIT)
	tv.in_cockpit = true
	tv._apply_view()
	await fly(tv, 2.0)
	# The zone's centre 12 km east of the jet: the jet inside its 30 km.
	var me: Vector3 = tv.player_world()
	var zone := {"system": "arrow", "pos": Vector2(me.x + 12000.0, me.y), "r": 30000.0, "ded": "ARROW ZONE"}
	tv.cockpit.raid_zone = zone
	await fly(tv, 1.0)
	print("DED ", tv.cockpit.ufc.lines(tv.cockpit.ufc_nav()) if tv.cockpit.ufc != null else [])
	if jet == "f35i":
		var pcd = tv.cockpit.pcd
		for f in [["TSD-1", "tsd"], ["CNI", "cni"]]:
			pcd._show(0, f[0])
			await fly(tv, 0.5)
			await RenderingServer.frame_post_draw
			var img: Image = (pcd.get_parent() as SubViewport).get_texture().get_image()
			var r: Rect2 = pcd.portals()[0]
			_png(img.get_region(Rect2i(r.position.floor(), r.size.ceil())), "zones_f35i_" + f[1])
		pcd._show(0, "TSD-1")
		await fly(tv, 0.5)
		await RenderingServer.frame_post_draw
		var img: Image = (pcd.get_parent() as SubViewport).get_texture().get_image()
		var g: Rect2 = pcd.glass()
		_png(img.get_region(Rect2i(g.position.floor(), g.size.ceil())), "zones_f35i_pcd")
	else:
		var c: Control = tv.cockpit
		check(String(c.mfds[1].real.state().shown) == "HSD", "the right MFD on the HSD (its first format)")
		tv.views.snap = Vector2(0.0, deg_to_rad(-22.0))
		await fly(tv, 1.0)
		await RenderingServer.frame_post_draw
		_png(root.get_texture().get_image(), "zones_f16i_cockpit")
		for sc in tv.cockpit_3d._screens:
			if c.mfds.find(sc[0]) == 1:
				_png((sc[1] as SubViewport).get_texture().get_image(), "zones_f16i_hsd")
		for vp in tv.cockpit_3d.find_children("*", "SubViewport", true, false):
			if vp.get_child_count() > 0 and vp.get_child(0).get("kind") == 2 and vp.get_child(0).has_method("_ded"):
				_png(vp.get_texture().get_image(), "zones_f16i_ded")
	print("RESULT PASS")
	tv.queue_free()
	await frames(5)
