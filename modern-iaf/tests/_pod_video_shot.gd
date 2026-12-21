# Dev helper (not run by tools/test.sh): real-render pictures of the targeting pod's video on the weapons range, the
# Graphics preset "Everything on": POD_JET=f16i (default; IAF_SIM_JET=f16d the Barak) the Litening's TGP format on the
# left MFD, slaved to the radar's designation on Target 1, NARO, zoom 4, in each of its picture modes (OSB 6:
# tgp_0.png WHOT, tgp_1.png BHOT, tgp_2.png TV); POD_JET=f35i the EOTS's TFLIR portal on Target 1 (tflir.png).
#   flock ~/.cache/iaf-gpu-bench.lock tools/godot_window.sh IAF_DEFAULT_SETTINGS=1 SHOT_DIR=<dir> POD_JET=f16i -- \
#     --log-file <temp> --resolution 1920x1080 --path modern-iaf -s ../modern-iaf/tests/_pod_video_shot.gd
extends "res://../tests/godot/base.gd"

const CELL := 640

var dir := ""
var tv: Node
var w
var c


## The game's button id of real OSB `r` (_mfd_s4_shot.gd).
static func gid(r: int) -> int:
	if r <= 5:
		return r
	if r <= 10:
		return r + 10
	if r <= 15:
		return 21 - r
	return 31 - r


func osb(i: int, r: int) -> void:
	c.mfds[i].press(gid(r))
	await fly(tv, 0.3)


func _tap(k: Key, shift := false) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = k
		e.physical_keycode = k
		e.shift_pressed = shift
		e.pressed = down
		tv._unhandled_input(e)


func _put(at: Vector3, hdg: float, up: float) -> void:
	var g = tv.mission_ground(Vector3(at.x, at.y, 0.0))
	var pos: Vector3 = tv.world_to_scene(Vector3(at.x, at.y, float(g if g != null else 0.0) + up))
	var v := Vector3(sin(deg_to_rad(hdg)), 0.0, -cos(deg_to_rad(hdg))) * 200.0
	tv.rig.position = pos
	tv.flight.start(settings().own_dir(), tv.player.fm_section, pos, Vector3(0, 0, hdg), v, airborne_flags())
	tv.gear_down = false
	tv.throttle = 0.8


func _start(id: int) -> Vector3:
	load("res://flight/fly.gd").prepare(id)
	tv = await start_mission(id)
	settings().mission_files_override = []
	tv.addon.out_dir = OS.get_temp_dir().path_join("pod-video-shot-%d" % OS.get_process_id())
	tv.addon.result = {"pass": true}
	w = tv.weapons
	c = tv.cockpit
	var t1 := Vector3.ZERO
	for e in tv.runtime.entities.values():
		if String(e.get("name", "")) == "Target 1":
			t1 = e.world
	t1.z = float(tv.mission_ground(t1))
	tv.views.set_cockpit(tv.views.COCKPIT)
	tv.in_cockpit = true
	tv._apply_view()
	return t1


## MFD `i`'s screen, CELL px.
func _mfd_shot(name: String, i: int) -> void:
	await fly(tv, 0.6)
	await RenderingServer.frame_post_draw
	for sc in tv.cockpit_3d._screens:
		if c.mfds.find(sc[0]) == i:
			var img: Image = (sc[1] as SubViewport).get_texture().get_image()
			img.convert(Image.FORMAT_RGB8)
			img.resize(CELL, CELL, Image.INTERPOLATE_LANCZOS)
			img.save_png(dir.path_join(name + ".png"))
			print("shot ", name, " ", c.eo.get("video", ""))


## The TGP on the left MFD (_mfd_s4_shot.gd _show).
func _show_tgp() -> void:
	var st: Dictionary = c.mfds[0].real.state()
	if not st.menu and String(st.shown) == "TGP":
		return
	var k: int = Array(st.slots).find("TGP")
	if k >= 0:
		await osb(0, 14 - k)
		return
	if not st.menu:
		await osb(0, 14 - int(st.primary))
	await osb(0, 19)


func _f16() -> void:
	var s := settings()
	var unit: String = sim_f16s().keys()[0]
	var db: String = s.records_db()
	var rec := ProjectSettings.globalize_path("res://data/db/units/%s.json" % unit)
	IafPilotLog.set_loadout(
		db, s.pilot(), unit, IafBriefing.put(rec, IafBriefing.put(rec, "", 5, "litening", false), 3, "gbu-12", true)
	)
	var t1 := await _start(sim_mission(String(sim_f16s()[unit]) + "_range"))
	IafPilotLog.set_loadout(db, s.pilot(), unit, "")
	_put(t1 - Vector3(9000.0, 0, 0), 90.0, 2500.0)
	_tap(KEY_R)  # the radar air to ground: its designation is the SPI
	await fly(tv, 1.0)
	w.select_ag()
	await fly(tv, 0.5)
	await _show_tgp()
	c.soi = 0
	w.radar.designate(t1.x, t1.y, t1.z, w.now)
	_tap(KEY_SLASH, true)
	await fly(tv, 1.0)
	w.mfd_event(0x20)  # NARO
	for i in 2:
		w.mfd_event(0x14)
	for k in 3:
		await _mfd_shot("tgp_%d" % k, 0)
		await osb(0, 6)


func _f35() -> void:
	var t1 := await _start(sim_mission("nevatim_range"))
	_put(t1 - Vector3(0.0, 12000.0, 0.0), 0.0, 3000.0)
	await fly(tv, 1.0)
	tv._command([90, 6, 0])  # the FLIR page key: TFLIR on the fourth portal
	await fly(tv, 0.5)
	w.eo.start(w.eo.FLIR, true, t1, w.now)
	w.mfd_event(0x14)
	w.mfd_event(0x14)
	await fly(tv, 1.5)
	await RenderingServer.frame_post_draw
	var pcd = c.pcd
	var img: Image = (pcd.get_parent() as SubViewport).get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	var r: Rect2 = pcd.portals()[3]
	var crop := img.get_region(Rect2i(r.position.floor(), r.size.ceil()))
	crop.resize(1280, int(1280.0 * crop.get_height() / crop.get_width()), Image.INTERPOLATE_LANCZOS)
	crop.save_png(dir.path_join("tflir.png"))
	print("shot tflir")


func run() -> void:
	if DisplayServer.get_name() == "headless":
		check(false, "needs a window")
		return
	await require_data()
	dir = OS.get_environment("SHOT_DIR")
	DirAccess.make_dir_recursive_absolute(dir)
	var s := settings()
	var p: Dictionary = load("res://shared/util/pref_choices.gd").preset("everything")
	for k in p:
		s.set(k, p[k])
	s.show_info = false
	if OS.get_environment("POD_JET") == "f35i":
		await _f35()
	else:
		await _f16()
	check(w.eo.mode == w.eo.FLIR and c.eo.get("camera", false), "the pod's camera runs")
	tv.queue_free()
	await frames(5)
