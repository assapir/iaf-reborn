# Dev helper (not run by tools/test.sh): the F-15I Ra'am manual's pictures of the displays, the UFC and the HUD
# (modern-iaf/docs/manuals.md §4), each `SHOT_DIR/d_<name>.jpg`: the Ra'am's Scramble air start at Hatzerim with a
# pair and the load LOAD. A display's picture is its own drawing (its viewport); the HUD's is the part HUD of the frame.
#   flock ~/.cache/iaf-gpu-bench.lock tools/godot_window.sh IAF_DEFAULT_SETTINGS=1 SHOT_DIR=<dir> -- --log-file <t> \
#     --resolution 2560x1440 --path modern-iaf -s ../modern-iaf/tests/_f15i_manual_shot.gd
extends "res://../tests/godot/base.gd"

const LOAD := (
	'{"1": {"id": "python-5", "count": 2}, "9": {"id": "python-5", "count": 2}, "2": "gbu-31", "8": "gbu-31",'
	+ ' "5": "gbu-28", "3": "aim-120", "7": "aim-120", "4": {"id": "gbu-39", "count": 4},'
	+ ' "6": {"id": "gbu-39", "count": 4}}'
)
const HUD := Rect2(0.385, 0.05, 0.23, 0.42)  # the combiner glass in the pilot's view, as a part of the frame


## An infrared missile flying at the jet, for the TEWS format's warning.
class FakeMissile:
	extends RefCounted
	var p0: Vector3
	var v: Vector3
	var t0: float

	func position(now: float) -> Vector3:
		return p0 + v * (now - t0)

	func velocity(_now: float) -> Vector3:
		return v


var dir := ""
var tv: Node
var c: Control
var w


func run() -> void:
	if DisplayServer.get_name() == "headless":
		check(false, "needs a window")
		return
	await require_data()
	dir = OS.get_environment("SHOT_DIR")
	check(dir != "", "SHOT_DIR is set")
	DirAccess.make_dir_recursive_absolute(dir)
	var s := settings()
	s.language = "en"
	s.show_info = false
	s.sim_jet = "f15i"
	s.invulnerable = true
	s.no_crashes = true
	s.mpd_frame = true
	IafPilotLog.set_loadout(s.records_db(), s.pilot(), "f15i", LOAD)
	var id := sim_mission("hatzerim_free")
	var fc := {"flight": 2, "area": "desert", "home": "Hatzerim", "seed": 7, "start_min": 600, "start": "air"}
	check(load("res://flight/fly.gd").prepare_free(id, fc), "the Ra'am's Scramble air start")
	s.free_combat = fc
	tv = await start_mission(id)
	s.mission_files_override = []
	IafPilotLog.set_loadout(s.records_db(), s.pilot(), "f15i", "")
	tv.addon.rules = {}
	tv.addon.result = {"pass": true}
	tv.addon.ui.visible = false
	tv.cockpit_3d.body_off = true
	tv.views.set_cockpit(tv.views.COCKPIT)
	tv.in_cockpit = true
	tv._apply_view()
	c = tv.cockpit
	w = tv.weapons
	await ground_streamed(tv, 30000, 10)
	w.master_arm = true
	await _systems()
	await _air_to_air()
	await _air_to_ground()
	await _low()
	s.mpd_frame = false


## ENG, OWS with two stored overloads, BIT in AUTO, VTRS with two displays picked, DTM, MENU 1, the ADI, the HSI; the
## UFC's DATA 1 and MENU 1; the HUD in navigation.
func _systems() -> void:
	for g in [1.0, 7.4, 8.9, 1.0, 7.9, 1.0]:
		c.mpd.ows_step(40000.0, 0.8, PackedInt32Array([0, 0, 0, 0, 0, 0, 0, 0, 0]), g)
	for f in ["ADI", "HSI", "ENG", "OWS"]:
		await _page(f.to_lower(), f)
	await _page("bit", "BIT", [20])
	await _page("vtrs", "VTRS", [3, 12, 7])
	await _page("menu1", "ENG", [11])
	tv._press([98, 0, 0])
	await _view("hud_nav")
	tv._command([250, 12, 0])
	await _ufc("ufc_menu1")
	tv._command([250, 12, 0])
	await _ufc("ufc_menu2")


func _air_to_air() -> void:
	var me: Vector3 = tv.flight.state().position
	var wing = null
	for p in tv.ai.pilots:
		var far: float = p.state().position.distance_to(me)
		if far > 30.0 and (wing == null or far < wing.state().position.distance_to(me)):
			wing = p
	check(wing != null, "the wingman")
	tv.cockpit_3d.clickable._system_put("jtids", 2.0, 0.0)
	if int(w.radar.mode) < 2:
		c.on_radar_event.call(0x2c)
	for i in 10:
		if w.stores.current_name().begins_with("AIM-120"):
			break
		w.stores.cycle(1)
	w.hud_mode = 2  # MRM
	for k in 8:
		var st: Dictionary = wing.state()
		_put(st.position - st.velocity.normalized() * 9000.0, st.heading, st.velocity)
		await fly(tv, 3.0)
		if not w.radar.contacts.is_empty():
			break
	c.on_radar_event.call(0x2a, String(w.radar.contacts[0].key))
	await fly(tv, 1.0)
	await _page("radar_aa", "AA_RDR")
	await _page("tsd", "TSD")
	await _page("armt", "ARMT")
	w.radar.lock_key(String(w.radar.contacts[0].key))
	w.radar.lock_stt()
	await fly(tv, 1.0)
	await _view("hud_mrm")


func _air_to_ground() -> void:
	c.on_radar_event.call(0x2b)
	c.mpd.show(0, "AG_RDR")
	await fly(tv, 4.0)
	await _page("radar_ag", "AG_RDR")
	for i in 12:
		if w.hud_mode >= 4 and w.stores.current_name().begins_with("GBU-28"):
			break
		w.select_ag()
		await fly(tv, 0.2)
	var st: Dictionary = tv.flight.state()
	_level(st, 150.0, 230.0)  # so low that the level jet's reticle is on the glass
	await fly(tv, 0.4)
	await _view("hud_cdip")


## 300 m over the Negev: terrain following coupled, the targeting pod's picture, a missile coming from ahead.
func _low() -> void:
	_level(tv.flight.state(), 300.0, 247.0)
	await ground_streamed(tv, 30000, 10)
	tv.cockpit_3d.clickable._system_put("nav_flir", 2.0, 0.0)
	w.nav.power_at = -1.0e6
	tv.cockpit_3d.switches[w.nav.TF_RDR] = 2.0
	tv.cockpit_3d.switches[w.nav.TF_COUPLE] = 1.0
	w._eo_start(2)
	c.mpd.show(0, "TF")
	c.mpd.show(1, "TGT_IR")
	await fly(tv, 3.0)
	await _keep("tf", c.mfds[0].get_viewport().get_texture().get_image())
	await _keep("tgt_ir", c.mfds[1].get_viewport().get_texture().get_image())
	var from: Array = w._units().filter(
		func(u): return int(u.klass) in w.ews.AIRCRAFT and u.key != w._me().get("key", "")
	)
	var o: Dictionary = w.own()
	var m := FakeMissile.new()
	m.p0 = o.pos + o.fwd * 8000.0
	m.v = -o.fwd * 300.0
	m.t0 = w.now
	w.rwr.launch(
		String(from[0].key),
		{"id": 9201, "pos": m.p0, "decoy": false, "m": m, "weapon": 570, "launcher": int(from[0].klass)}
	)
	await _page("tews", "TEWS")


func _put(at: Vector3, hdg: float, v: Vector3) -> void:
	var flags := airborne_flags(tv.real_data)
	flags["sixdof_data"] = settings().sixdof_data()
	tv.rig.position = at
	tv.flight.start(settings().own_dir(), tv.player.fm_section, at, Vector3(0, 0, hdg), v, flags)
	tv.gear_down = false


## At `up` m over the ground, at `v` m/s on its heading.
func _level(st: Dictionary, up: float, v: float) -> void:
	var g = tv.terrain.height_at(st.position)
	var h := deg_to_rad(float(st.heading))
	var at := Vector3(st.position.x, up + float(g if g != null else 0.0), st.position.z)
	_put(at, st.heading, Vector3(sin(h), 0, -cos(h)) * v)


## Format `f` on the right MPD (A/G RDR and the A/A one on the left), its push buttons `pbs` pressed.
func _page(name: String, f: String, pbs := []) -> void:
	var u := 0 if f.ends_with("_RDR") else 1
	c.mpd.show(u, f)
	await frames(3)
	for pb in pbs:
		for osb in range(1, 21):
			if c.mfds[u].f15.pb_of(osb) == pb:
				c.mfds[u].f15.press(osb)
	await fly(tv, 0.5)
	await _keep(name, c.mfds[u].get_viewport().get_texture().get_image())


func _ufc(name: String) -> void:
	await fly(tv, 0.3)
	await _keep(name, (tv.cockpit_3d._ufc[1] as SubViewport).get_texture().get_image())


func _view(name: String) -> void:
	c.focal_3d = 0.0
	tv.views.snap = Vector2.ZERO
	await fly(tv, 0.6)
	await RenderingServer.frame_post_draw
	var img: Image = root.get_texture().get_image()
	var size := Vector2(img.get_size())
	await _keep(name, img.get_region(Rect2i(Rect2(HUD.position * size, HUD.size * size))))


func _keep(name: String, img: Image) -> void:
	img.convert(Image.FORMAT_RGB8)
	print("SHOT ", name, " ", img.get_size(), " ", w.stores.current_name(), " ", w.hud_mode)
	var png := dir.path_join("d_%s.png" % name)
	img.save_png(png)
	var args := [png, "-strip", "-sampling-factor", "4:4:4", "-quality", "82", png.get_basename() + ".jpg"]
	check(OS.execute("magick", args) == 0, "saved d_%s" % name)  # (Godot's own JPEG halves the colours)
	DirAccess.remove_absolute(png)
