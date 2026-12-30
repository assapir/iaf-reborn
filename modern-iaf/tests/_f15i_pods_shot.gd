# Dev helper (not run by tools/test.sh): the F-15I's EW and pod formats (docs/f15i.md §4.6) in a real render, with the
# display frame on: the Ra'am's Scramble air start at Hatzerim with a pair, put 300 m over the Negev, the navigation
# pod on (NAV FLIR ON, warm; TF RDR ON, TF COUPLE), the targeting pod looking ahead, the jammer on and an infrared
# missile at the jet from ahead (the MAW's warning). Pictures (SHOT_OUT): f15i_pods_<view>.png with the left MPD's TF,
# the right MPD's TGT IR and the MPCD's TEWS. Views: "photo" (the F-15E photo's camera, _f15i_cockpit_shot.gd's),
# "mpd_l", "mpd_r", "mpcd" (each display close), "hud" (the UFC close) and "ahead" (the wide view: the HUD on its
# combiner, with the TF cues over the navigation FLIR's picture; the zoomed views draw no HUD).
#   flock ~/.cache/iaf-gpu-bench.lock tools/godot_window.sh IAF_DEFAULT_SETTINGS=1 SHOT_OUT=<dir> -- --log-file <t> \
#     --resolution 1920x1080 --path modern-iaf -s ../modern-iaf/tests/_f15i_pods_shot.gd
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


const VIEWS := [
	["photo", -1.98, -4.41, 83.3],
	["mpd_l", -17.5, -10.5, 22.0],
	["mpd_r", 17.5, -10.5, 22.0],
	["mpcd", 0.0, -22.3, 20.0],
	["hud", 0.0, -4.0, 32.0],
	["ahead", 0.0, 0.0, 0.0],
]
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
	var c: Control = tv.cockpit
	var w = tv.weapons
	if c.mpd == null or w.nav == null:
		check(false, "the display frame and the navigation pod")
		return
	# 300 m over the ground ahead, level at 480 kt.
	var st: Dictionary = tv.flight.state()
	var g = tv.terrain.height_at(st.position)
	var pos: Vector3 = st.position + Vector3(0, 300.0 + float(g if g != null else 0.0) - st.position.y, 0)
	tv.flight.start(
		s.own_dir(), tv.player.fm_section, pos, Vector3(0, 0, st.heading), Vector3(247, 0, 0), airborne_flags()
	)
	tv.gear_down = false
	await ground_streamed(tv, 30000, 10)
	var ctl = tv.cockpit_3d.clickable
	ctl._system_put("nav_flir", 2.0, 0.0)
	w.nav.power_at = -1.0e6
	tv.cockpit_3d.switches[w.nav.TF_RDR] = 2.0
	tv.cockpit_3d.switches[w.nav.TF_COUPLE] = 1.0
	w._eo_start(2)
	tv._command([70, 0, 0])  # the jammer
	c.mpd.show(0, "TF")
	c.mpd.show(1, "TGT_IR")
	c.mpd.show(2, "TEWS")
	await fly(tv, 2.0)
	# An infrared missile from 8 km ahead, launched by the wingman's place (the MAW's "M").
	var from: Dictionary = {}
	for u in w._units():
		if int(u.klass) in w.ews.AIRCRAFT and String(u.key) != String(w._me().get("key", "")):
			from = u
			break
	var o: Dictionary = w.own()
	var m := FakeMissile.new()
	m.p0 = o.pos + o.fwd * 8000.0
	m.v = -o.fwd * 300.0
	m.t0 = w.now
	var rec := {"id": 9201, "pos": m.p0, "decoy": false, "m": m, "weapon": 570, "launcher": int(from.get("klass", 2))}
	w.rwr.launch(String(from.get("key", "")), rec)
	await fly(tv, 1.0)
	for v in VIEWS:
		await _shot(v, dir)
	s.mpd_frame = false


func _shot(v: Array, dir: String) -> void:
	tv.views.lean_to = PHOTO_LEAN if v[0] == "photo" else null
	var cp = tv.cockpit
	# Across 0: the wide view (focal_3d 0), the only one that draws the HUD (cockpit.gd: a set focal is the MFD view).
	cp.focal_3d = 0.0 if v[3] == 0.0 else cp.get_viewport_rect().size.x / 2.0 / tan(deg_to_rad(v[3]) / 2.0)
	tv.views.snap = Vector2(deg_to_rad(v[1]), deg_to_rad(v[2]))
	await fly(tv, 0.6)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(dir.path_join("f15i_pods_%s.png" % v[0]))
	var n: Dictionary = cp.nav
	print("SHOT ", v[0], " tf ", n.get("active", false), " maw ", cp.ews.get("maw", []).size())
