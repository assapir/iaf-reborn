# Dev helper (not run by tools/test.sh): the F-15C Baz manual's pictures of the displays, the HUD and the helmet
# (modern-iaf/docs/manuals.md §4), each `SHOT_DIR/d_<name>.jpg`, from the Baz's own missions, the jet put in the air
# where the picture needs it. A display's picture is the display's part of the frame (its glass and a margin), the
# head turned to it; the HUD's and the helmet's a fixed part. SHOT_GROUP: the group to take, one a run:
# - mpcd: MENU, ARMT with a full load, TSD, HSI, BIT; the up-front display's COMM, DATA 1, MENU 1 and a typed number;
#   the HUD in ADI; the HSI steering to a point; the fuel gauge;
# - aa: the radar scope in RWS, TWS and STT, the HUD with an AIM-120, a Python 5 and the gun, the helmet;
# - ag: the HUD with a GBU-31 before and inside its bracket, and the gun on the ground;
# - ils: the HSI and the HUD on the localizer, the gear down;
# - ew: the warning scope at its test, then with a missile launched at the jet;
# - night: the cockpit lit at night.
#   flock ~/.cache/iaf-gpu-bench.lock tools/godot_window.sh IAF_DEFAULT_SETTINGS=1 SHOT_GROUP=<group> SHOT_DIR=<dir> \
#     -- --resolution 3840x2160 --path modern-iaf -s ../modern-iaf/tests/_f15c_manual_shot.gd --log-file <temp>
extends "res://../tests/godot/base.gd"

const Baz := preload("res://tests/_f15c_jet.gd")
const MISSION := {
	"mpcd": "tel_nof_free",
	"aa": "f15c_air_to_air_drone",
	"ag": "f15c_ground_attack_guided",
	"ils": "f15c_navigation_instruments",
	"ew": "f15c_threats_rwr",
	"night": "f15c_ground_night",
}
## The full load of the armament page's picture.
const LOAD := {
	"0": "cft",
	"1": {"id": "python-5", "count": 2},
	"2": "gbu-31",
	"3": "aim-120",
	"4": "aim-120",
	"5": "tank-610",
	"6": "aim-120",
	"7": "aim-120",
	"8": "gbu-31",
	"9": {"id": "python-5", "count": 2},
}
## A display: [its node, the head's yaw and pitch to start from, the view across (degrees), the margin (of its size)].
const AT := {
	"vsd": ["MPD_L", -13.0, -10.0, 20.0, 0.06],
	"rwr": ["MPD_R", 14.0, -10.0, 20.0, 0.06],
	"mpcd": ["MPCD", -18.5, -18.0, 22.0, 0.06],
	"ufcd": ["UFC_LCD", 0.0, -10.0, 24.0, 0.06],
	"hsi": ["HSI_CARD", 0.0, -24.0, 20.0, 0.25],
	"fire": ["lamp_eng_fire_0,lamp_eng_fire_1,lamp_amad_fire,FIRE_EXT", -20.0, -8.0, 24.0, 0.2],
	"gear": ["gear_handle,lamp_gear_nose_0,lamp_gear_left_0,lamp_gear_right_0,lamp_flap_down", -24.0, -24.0, 24.0, 0.3],
	"fuel": ["FUEL_QTY", 18.0, -20.0, 20.0, 1.6],
}
const HELMET := Rect2(0.396, 0.37, 0.213, 0.2)  # its symbols, close enough to read the numbers in print
const ILS_SLOPE := 3.1
const HUD := Rect2(0.41, 0.17, 0.18, 0.28)  # its glass in that view, as a part of the frame

var dir := ""
var tv: Node
var w


func run() -> void:
	if DisplayServer.get_name() == "headless":
		check(false, "needs a window")
		return
	await require_data()
	dir = OS.get_environment("SHOT_DIR")
	DirAccess.make_dir_recursive_absolute(dir)
	var group := OS.get_environment("SHOT_GROUP")
	var s := settings()
	s.language = "en"
	s.show_info = false
	var p: Dictionary = load("res://shared/util/pref_choices.gd").preset("everything")
	for k in p:
		s.set(k, p[k])
	Baz.register(s)
	var id := sim_mission(MISSION[group])
	check(load("res://flight/fly.gd").prepare(id), "%s prepared" % MISSION[group])
	s.set_jet("f15c")
	if group == "mpcd":
		_arm(s)
	tv = await start_mission(id)
	s.mission_files_override = []
	tv.addon.out_dir = OS.get_temp_dir().path_join("f15c-manual-shot-%d" % OS.get_process_id())
	tv.addon.rules = {}
	tv.addon.result = {"pass": true}
	tv.addon.ui.visible = false
	tv.cockpit_3d.body_off = true
	w = tv.weapons
	tv.views.set_cockpit(tv.views.COCKPIT)
	tv.in_cockpit = true
	tv._apply_view()
	await call("_" + group)
	tv.queue_free()
	await frames(5)


## The full load on the player's jet.
func _arm(s: Node) -> void:
	var m: Dictionary = s.mission_files_override[0].data
	Baz.rebadge(m)
	var unit: String = s.disk_path("res://data/db/units/f15c.json")
	var weapons: String = s.disk_path("res://data/db/weapons")
	var a: Dictionary = JSON.parse_string(IafBriefing.arming(unit, weapons, JSON.stringify(LOAD), ""))
	check(not a.blocked and a.unmet.is_empty(), "the full load is allowed (%s)" % [a.unmet])
	var flight := int(load("res://shared/mission/mission_runtime.gd").player_flight(m).flight)
	s.arm_loadouts = {flight: JSON.parse_string(IafBriefing.sim_load(unit, weapons, JSON.stringify(LOAD)))}
	s.arm_cft = true


## The jet in the air at `at` (the scene's), heading `hdg` and pitch (degrees), at `v` m/s.
func _air(at: Vector3, hdg: float, v := 230.0, pitch := 0.0, gear := false) -> void:
	var fw := Basis.from_euler(Vector3(deg_to_rad(pitch), -deg_to_rad(hdg), 0.0)) * Vector3.FORWARD
	var flags := airborne_flags(tv.real_data)
	flags["sixdof_data"] = settings().sixdof_data()
	flags["cft"] = settings().arm_cft
	tv.rig.position = at
	tv.flight.start(settings().own_dir(), tv.player.fm_section, at, Vector3(pitch, 0, hdg), fw * v, flags)
	tv.gear_down = gear
	tv.throttle = 0.7
	await fly(tv, 1.0)


## Over the mission's place, `up` m above the sea.
func _here(up: float) -> Vector3:
	return Vector3(tv.rig.position.x, up, tv.rig.position.z)


func _turn(node: String, to: float) -> void:
	var rows: Array = tv.cockpit_3d.clickable._controls.filter(func(e): return e[0].name == node)
	check(rows.size() == 1, "%s: a control" % node)
	tv.cockpit_3d.clickable.put(rows[0][1], to)
	await fly(tv, 0.4)


## Display `at` (AT) as d_<name>.jpg: its glass's box in the frame and a margin, the head turned until it is centred.
func _display(name: String, at: String) -> void:
	var v: Array = AT[at]
	_across(v[3])
	var look := Vector2(v[1], v[2])
	var box := Rect2()
	for _i in 3:
		tv.views.snap = Vector2(deg_to_rad(look.x), deg_to_rad(look.y))
		await fly(tv, 0.5)
		await RenderingServer.frame_post_draw
		box = _box(v[0])
		var off := (box.get_center() - Vector2(0.5, 0.5)) * float(v[3])
		look += Vector2(off.x, -off.y * 9.0 / 16.0)
	_save_part(name, box.grow_individual(box.size.x * v[4], box.size.y * v[4], box.size.x * v[4], box.size.y * v[4]))


## The box of the meshes of the nodes `named` (with commas) in the frame, as parts of the frame.
func _box(named: String) -> Rect2:
	var cam: Camera3D = tv.cockpit_3d.camera
	var parts := []
	for n in named.split(","):
		var node: Node3D = tv.cockpit_3d.find_child(n, true, false)
		parts.append_array([node] if node is MeshInstance3D else node.find_children("*", "MeshInstance3D", true, false))
	var box := Rect2()
	for part in parts:
		var b: AABB = part.global_transform * part.get_aabb()
		for k in 8:
			var q := cam.unproject_position(b.get_endpoint(k))
			box = Rect2(q, Vector2.ZERO) if box == Rect2() else box.expand(q)
	var screen := cam.get_viewport().get_visible_rect().size
	return Rect2(box.position / screen, box.size / screen)


## The view across, in degrees.
func _across(deg: float) -> void:
	tv.cockpit.focal_3d = tv.cockpit.get_viewport_rect().size.x / 2.0 / tan(deg_to_rad(deg) / 2.0)


## The HUD as the pilot sees it, looking ahead with the game's own lens (the HUD draws in no other).
func _view(name: String) -> void:
	tv.cockpit.focal_3d = 0.0
	tv.views.snap = Vector2.ZERO
	await fly(tv, 0.8)
	await RenderingServer.frame_post_draw
	_save_part(name, HUD)


func _save_part(name: String, part: Rect2) -> void:
	var img: Image = root.get_texture().get_image()
	var size := Vector2(img.get_size())
	var cut := Rect2i(Rect2(part.position * size, part.size * size)).intersection(Rect2i(Vector2i.ZERO, img.get_size()))
	img = img.get_region(cut)
	img.convert(Image.FORMAT_RGB8)
	if img.get_width() > 1200:
		img.resize(1200, 1200 * img.get_height() / img.get_width(), Image.INTERPOLATE_LANCZOS)
	check(img.save_jpg(dir.path_join("d_%s.jpg" % name), 0.88) == OK, "saved d_%s" % name)


func _mpcd() -> void:
	await _air(_here(4500.0), 200.0)
	await fly(tv, 3.0)
	await _view("hud_nav")
	await _display("hsi_nav", "hsi")
	await _display("fuel", "fuel")
	tv.cockpit_3d.clickable.put(
		tv.cockpit_3d.clickable._controls.filter(func(e): return e[0].name == "FIRE_EXT")[0][1], -1.0
	)
	await _display("fire", "fire")
	await _turn("FIRE_EXT", 0.0)
	for f in ["TSD", "HSI", "BIT", "ARMT"]:
		tv.cockpit.mpd.show(2, f)
		await _display("mpcd_" + f.to_lower(), "mpcd")
	tv.cockpit.mfds[2].press(20)
	await _display("mpcd_menu", "mpcd")
	for page in [["data1", 65], ["menu1", 67], ["comm", 69]]:
		tv._command([250, page[1], 0])
		await _display("ufcd_" + page[0], "ufcd")
	for k in [2, 5, 1, 41, 3]:
		tv._command([250, k, 0])
		await fly(tv, 0.1)
	await _display("ufcd_typed", "ufcd")


## The jet `dist` m behind drone `d`, at its velocity.
func _behind(d, dist: float, side := 0.0, up := 0.0) -> void:
	var st: Dictionary = d.state()
	var fw: Vector3 = st.velocity.normalized()
	var at: Vector3 = st.position - fw * dist + fw.cross(Vector3.UP).normalized() * side + Vector3(0, up, 0)
	await _air(at, float(st.heading), st.velocity.length())


func _lock(d) -> bool:
	for i in 60:
		if w.radar.lock_key(String(d.ent.key)) or String(w.radar.locked().get("key", "")) == String(d.ent.key):
			return true
		await fly(tv, 0.25)
	return false


func _aa() -> void:
	var d = tv.ai.pilots.filter(func(p): return String(p.ent.name).begins_with("Drone 1"))[0]
	await _behind(d, 14000.0)
	await _turn("RADAR", 1.0)
	await _turn("MASTER_ARM", 1.0)
	await _turn("BAZ_RDR_RANGE", 1.0)
	tv._press([251, 2, 0])  # the medium-range missile
	await fly(tv, 12.0)
	await _display("vsd_rws", "vsd")
	await _turn("BAZ_RDR_MODE", 1.0)
	await fly(tv, 8.0)
	await _display("vsd_tws", "vsd")
	await _turn("BAZ_RDR_MODE", 0.0)
	await fly(tv, 4.0)
	check(await _lock(d), "Drone 1 locked")
	w.radar.lock_stt()  # as the lock key pressed again: a single target track
	await fly(tv, 3.0)
	print("locked in ", w.radar.mode)
	await _display("vsd_stt", "vsd")
	await _view("hud_mrm")
	await _behind(d, 2500.0)
	tv._press([251, 1, 0])  # the Python
	await fly(tv, 1.0)
	print("locked ", await _lock(d))
	tv._press([280, 0, 0])
	await fly(tv, 1.0)
	await _view("hud_srm")
	# The helmet: the track kept, the drone about 54° left and above, the head on it (the helmet's symbols need the
	# HUD's glass out of the view; the line of sight is VIEW_3D_LOOK_DOWN_DEG under the head).
	tv.cockpit.focal_3d = 0.0
	await _behind(d, 285.0, 390.0, -130.0)
	tv.views.snap = null
	for i in 25:
		var b: Basis = tv.views.player.global_basis.orthonormalized()
		var v: Vector3 = b.inverse() * (d.node.global_position - tv.camera.global_position)
		var up := atan2(v.y, Vector2(v.x, v.z).length()) + deg_to_rad(tv.cockpit.VIEW_3D_LOOK_DOWN_DEG)
		tv.views.set_head(Vector2(atan2(v.x, -v.z), up))
		await fly(tv, 0.1)
	print("locked helmet ", w.radar.has_lock(), " ", tv.cockpit.dash())
	Engine.time_scale = 0.0  # the drone and its symbols of one moment, at any frame rate
	await frames(10)
	await RenderingServer.frame_post_draw
	_save_part("helmet", HELMET)
	Engine.time_scale = 1.0
	tv.views.set_cockpit(tv.views.COCKPIT)
	tv._apply_view()
	tv._press([305, 2, 0])  # the gun
	await _behind(d, 700.0, 0.0, -20.0)
	print("locked ", await _lock(d))
	await _view("hud_gun")


func _ag() -> void:
	var t: Dictionary = _named(tv.runtime, "Target 1")
	print("target ", t.get("world"))
	await _air(tv.world_to_scene(Vector3(t.world.x, t.world.y - 26000.0, 5500.0)), 0.0, 240.0)
	await _turn("MASTER_ARM", 1.0)
	tv._press([60, 0, 0])
	await fly(tv, 3.0)
	print("ag ", w.stores.current_name(), " ", w.ag.gps)
	await _view("hud_gbu_far")
	for i in 400:
		if w.ag.gps.get("in_range", false):
			break
		await fly(tv, 0.25)
	await fly(tv, 2.0)
	print("in range ", w.ag.gps.get("in_range"))
	await _view("hud_gbu")
	for i in 25:
		if "20" in String(w.stores.current_name()):
			break
		tv._press([60, 0, 0])
		await fly(tv, 0.3)
	print("gun: ", w.stores.current_name())
	var g: float = float(tv.mission_ground(t.world))
	await _air(tv.world_to_scene(Vector3(t.world.x, t.world.y - 4200.0, g + 800.0)), 0.0, 200.0)
	tv.scripted_stick = Vector2(0.0, -0.4)  # into a shallow dive at the target
	for i in 60:
		var to: Vector3 = tv.world_to_scene(Vector3(t.world.x, t.world.y, g)) - tv.rig.position
		if float(tv.flight.state().pitch) < rad_to_deg(atan2(to.y, Vector2(to.x, to.z).length())) + 1.0:
			break
		await fly(tv, 0.1)
	tv.scripted_stick = null
	await _view("hud_gun_ag")
	print("dive ", tv.flight.state().pitch, " at ", tv.player_world())


## 5 km from the home base's runway on its ILS, a little off the path.
func _ils() -> void:
	var b: Dictionary = settings().load_ibx(settings().own_dir().path_join("iaf.ibx"))["TelNof"]
	var hdg := float(b.RunwayNumber)
	var back := deg_to_rad(hdg + 180.0 - 0.5)
	var at := Vector2(float(b.LineupLocX), float(b.LineupLocY)) + Vector2(sin(back), cos(back)) * 5000.0
	var up := float(b.LineupLocZ) + 5000.0 * tan(deg_to_rad(ILS_SLOPE))
	await _turn("BAZ_STEER_MODE", 2.0)
	await _turn("BAZ_HSI_CRS", hdg / 360.0)
	await _air(tv.world_to_scene(Vector3(at.x, at.y, up)), hdg, 85.0, -3.0, true)
	print("ils ", tv.flight.ils(), " runway ", hdg)
	await _view("hud_ils")
	print("ils ", tv.flight.ils())
	await _display("hsi_ils", "hsi")
	await fly(tv, 8.0)
	await _display("gear", "gear")


func _ew() -> void:
	var rg: Node = tv.addon.get_node_or_null("Range")
	var bull := Vector2(float(rg.spec.circle.at[0]), float(rg.spec.circle.at[1]))
	await _air(tv.world_to_scene(Vector3(bull.x, bull.y + 60000.0, 3600.0)), 180.0, 231.5)
	w.ews.twd_button(4)
	await _display("tews_test", "rwr")
	tv.flight.ap_set_route(
		PackedFloat64Array([bull.x, bull.y, 3600.0, 0.0, 0.0, bull.x, bull.y - 40000.0, 3600.0, 0.0, 0.0])
	)
	tv.flight.ap_engage(2, 0)
	Engine.time_scale = 4.0
	for i in 600:
		if w.rwr.any_launch():
			break
		await fly(tv, 1.0)
	Engine.time_scale = 1.0
	check(w.rwr.any_launch(), "a missile launched at the jet")
	await _display("tews_launch", "rwr")


func _night() -> void:
	tv._press([200, 0, 0])
	Engine.time_scale = 8.0
	await fly(tv, 90.0)
	Engine.time_scale = 1.0
	_across(80.0)
	tv.views.snap = Vector2(0.0, deg_to_rad(-20.0))
	await fly(tv, 1.0)
	await RenderingServer.frame_post_draw
	_save_part("night", Rect2(0.0, 0.0, 1.0, 1.0))
