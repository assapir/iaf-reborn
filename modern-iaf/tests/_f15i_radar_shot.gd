# Dev helper (not run by tools/test.sh): the F-15I's radar formats and TSD (docs/f15i.md §4.3) in a real render, with
# the display frame on: the Ra'am's Scramble air start at Hatzerim with a pair, the player put 6 km behind its wingman,
# the radar in RWS. Pictures (SHOT_OUT): f15i_radar_aa_<view>.png with the left MPD's A/A radar (the wingman bugged)
# and the MPCD's TSD (the data link on: the wingman's track), then f15i_radar_ag_<view>.png with the left MPD's A/G
# radar (the real beam map over the Negev); f15i_radar_aa2_mpd_l.png the A/A radar with VS, E-2, GMTR HI and RCD
# recording. Views: "photo" (the F-15E photo's camera, _f15i_cockpit_shot.gd's), "mpd_l"
# and "mpcd" (the left MPD and the MPCD close).
#   flock ~/.cache/iaf-gpu-bench.lock tools/godot_window.sh IAF_DEFAULT_SETTINGS=1 SHOT_OUT=<dir> -- --log-file <t> \
#     --resolution 1920x1080 --path modern-iaf -s ../modern-iaf/tests/_f15i_radar_shot.gd
extends "res://../tests/godot/base.gd"

const VIEWS := [["photo", -1.98, -4.41, 83.3], ["mpd_l", -17.5, -10.5, 22.0], ["mpcd", 0.0, -22.3, 20.0]]
const PHOTO_LEAN := Vector3(-0.0125, 0.009, 0.029) * 0.5

var tv: Node


func run() -> void:
	if DisplayServer.get_name() == "headless":
		check(false, "needs a window")
		return
	await require_data()
	var s := settings()
	s.show_info = false
	s.sim_jet = "f15i"
	s.invulnerable = true
	s.mpd_frame = true
	var dir := OS.get_environment("SHOT_OUT")
	DirAccess.make_dir_recursive_absolute(dir)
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
	tv.addon.rules = {}
	tv.addon.result = {"pass": true}
	tv.addon.ui.visible = false
	await ground_streamed(tv, 30000, 10)
	var c: Control = tv.cockpit
	var w = tv.weapons
	if c.mpd == null:
		check(false, "the display frame")
		return
	# The wingman 6 km ahead on the nose: the flight's other jet, the AI pilot farthest from the player.
	var me: Vector3 = tv.flight.state().position
	var wing = null
	for p in tv.ai.pilots:
		var st: Dictionary = p.state()
		print("PILOT ", p.ent.get("name", ""), " ", st.position.distance_to(me))
		if (
			st.position.distance_to(me) > 30.0
			and (wing == null or st.position.distance_to(me) < wing.state().position.distance_to(me))
		):
			wing = p
	tv.cockpit_3d.clickable._system_put("jtids", 2.0, 0.0)
	if int(w.radar.mode) < 2:
		c.on_radar_event.call(0x2c)
	c.mpd.show(0, "AA_RDR")
	c.mpd.show(1, "HSI")
	c.mpd.show(2, "TSD")
	# Behind the wingman again each 3 s (it turns back to rejoin) until a frame lists it.
	for k in 6:
		if wing != null:
			var st: Dictionary = wing.state()
			var pos: Vector3 = st.position - st.velocity.normalized() * 6000.0
			var hd := float(st.heading)
			tv.flight.start(s.own_dir(), tv.player.fm_section, pos, Vector3(0, 0, hd), st.velocity, airborne_flags())
			tv.gear_down = false
		await fly(tv, 3.0)
		print("SCAN ", k, " units ", w._units().size(), " contacts ", w.radar.contacts.size(), " emit ", w.radar.emit)
		if not w.radar.contacts.is_empty():
			break
	for ct in w.radar.contacts:  # bug the first contact (TMS up's lock_key)
		c.on_radar_event.call(0x2a, String(ct.key))
		break
	await fly(tv, 1.0)
	for v in VIEWS:
		await _shot(v, dir, "aa")
	# The APG-70's legends at work (docs/f15i.md §4.3): VS boxed as fig. 1-28 has it, E-2, GMTR HI, the left MPD
	# recording (its clock time for RCD).
	for pb in [8, 17, 4, 12]:
		for osb in range(1, 21):
			if c.mfds[0].f15.pb_of(osb) == pb:
				c.mfds[0].f15.press(osb)
	await fly(tv, 1.0)
	await _shot(VIEWS[1], dir, "aa2")
	for pb in [8, 17, 12]:
		for osb in range(1, 21):
			if c.mfds[0].f15.pb_of(osb) == pb:
				c.mfds[0].f15.press(osb)
	# TMS forward: RAM in RWS on the bugged wingman (aa_ram), then TWS with HDR (aa_hdr).
	w.radar_event(w.RADAR_TMS, 4)
	await fly(tv, 1.0)
	await _shot(VIEWS[1], dir, "aa_ram")
	w.radar_event(w.RADAR_TMS, 4)
	w.radar_event(w.RADAR_TMS, 2)
	w.radar_event(w.RADAR_TMS, 4)
	await fly(tv, 1.0)
	await _shot(VIEWS[1], dir, "aa_hdr")
	c.on_radar_event.call(0x2b)  # A-G
	c.mpd.show(0, "AG_RDR")
	await fly(tv, 4.0)
	for v in VIEWS:
		await _shot(v, dir, "ag")
	# PB8 PVU (A4): the position-update page, errors settling, then settled with MN picked.
	for osb in range(1, 21):
		if c.mfds[0].f15.pb_of(osb) == 8:
			c.mfds[0].f15.press(osb)
			break
	await fly(tv, 1.0)
	await _shot(VIEWS[1], dir, "pvu")
	await fly(tv, 9.0)
	await _shot(VIEWS[1], dir, "pvu_settled")
	s.mpd_frame = false


func _shot(v: Array, dir: String, tag: String) -> void:
	tv.views.lean_to = PHOTO_LEAN if v[0] == "photo" else null
	var cp = tv.cockpit
	cp.focal_3d = cp.get_viewport_rect().size.x / 2.0 / tan(deg_to_rad(v[3]) / 2.0)
	tv.views.snap = Vector2(deg_to_rad(v[1]), deg_to_rad(v[2]))
	await fly(tv, 0.6)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(dir.path_join("f15i_radar_%s_%s.png" % [tag, v[0]]))
	print("SHOT ", tag, " ", v[0], " mode ", tv.weapons.radar.mode, " contacts ", tv.weapons.radar.contacts.size())
