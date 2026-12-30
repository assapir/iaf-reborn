# Dev helper (not run by tools/test.sh): the F-15I's 3D cockpit (docs/f15i.md §4.1) in a real render, parked cold at
# Hatzerim (the free flight's start, the player's jet made the Ra'am, unit number 5), then powered by the Start engine
# command: SHOT_OUT/f15i_<view>[_night].png. Views ([name, head yaw, head pitch, view across] deg; the
# head's pitch over the 3D cockpit's own 12° look-down, the view across 0 the wide view):
#   - "photo": the camera of the F-15E photo from the seat (Commons "F-15e cockpit.jpg"), solved on the panel and the
#     windscreen arch: 2.9 cm behind the eye, 1.25 cm left, 0.9 cm up (PHOTO_LEAN, the cockpit-view model's half size),
#     83.3° across 16:9 (53.1° high), 16.4° down, 2.0° left (docs/f15i.md §4.1);
#   - "cold": the same, the jet cold (before the start: the displays dark);
#   - "hsi": the right MPD close (the HSI in INST);
#   - "emd": the engine monitor display close (docs/f15i.md §4.1);
#   - ahead, up, down, the consoles, the throttles and the stick, the right wall;
#   - throttle, handles, panel_l, panel_r: close on the throttle grips, the handles on the left, the consoles' panels;
#   - arch, arch_l, arch_r: the windscreen's arch and the canopy's front frame with its parts, close and to each side;
#   - seat, standby, gear: close on the left ejection handle and its safety lever, the standby instruments, the gear
#     panel;
#   - "rear": the rear cockpit past the seat;
#   - the intake and the wings either side, past the seat's head box (the exterior's cockpit cut).
# SHOT_COLD=1: every view of the cold jet (*_cold.png): no power, the instruments' flags in view, the seat LOCKED.
# SHOT_PROBE=1: the main panel's light terms printed and knocked out one by one (_probe).
# SHOT_ONLY=<name>[,<name>…]: only those. Night: pass `-- --hour 22` (files *_night.png).
# SHOT_SCRAMBLE=<s>: that long into the Scramble, which starts in the air with enemies, not the start on the ground.
# SHOT_SEED=<n>: the Scramble's draw (its enemy).
# SHOT_FACE=<km>: with it, that far from the nearest enemy aircraft and pointed at it (a target on the radar, its
# radar on the warning display).
# SHOT_HEADING=<deg>: with it, the jet turned to that heading (the sun from another side).
# SHOT_FIRE_TEST=1: the powered views with FIRE EXT held at TEST (both engine fire lights lit).
# SHOT_ADF=1: UHF 1's ADF on (the HSI's ADF symbol on Ramon's tower, docs/f15i.md §4.4).
# SHOT_UFC=menu: the UFC's MENU 1 (docs/f15i.md §4.5; else its DATA 1); the "ufc" view is its close-up.
# SHOT_MPCD=<format id>: that format on the MPCD (e.g. TSD, TEWS); "menu" its MENU 1.
# SHOT_UFC_KEYS=12,12: those UFC keys pressed in turn (command 250's numbers, ufc::F15Key::from_id) before the views.
# SHOT_MPD=1: the displays in INST (docs/f15i.md §4.2): the left MPD the A/A radar, the MPCD the ADI, the right MPD
# the HSI; SHOT_MPD=menu the left MPD's MENU 1 too.
# SHOT_STICK=x,y: the stick held there (-1..1: x roll right, y pull) for the powered views, the files
#   *_stick<x>_<y>: the centre stick, the right glove on it and the control surfaces seen from the seat moving with it.
# SHOT_CANOPY=1: the powered views with the canopy open (the files *_open), as the photo from the seat.
# SHOT_CAUTIONS=1: MPD cautions on (fig. 1-11, docs/f15i.md §4.2): the left generator OFF, the bingo at 12,700 lb, the
# yaw CAS OFF and the hook DOWN (L GEN, BINGO FUEL, CAS YAW, HOOK on the right MPD); SHOT_CAUTIONS=left moves them to
# the left MPD (MASTER CAUTION held, the castle left).
# SHOT_HIDE=name,... hides those nodes (a knock-out: "cockpit_cut" the jet's own exterior, "shell" the
# FlightGear shell).
# SHOT_SIZE=<w>x<h>: the pictures' size whatever the window's (_notebook_shot.gd's NB_SIZE).
#   flock ~/.cache/iaf-gpu-bench.lock tools/godot_window.sh IAF_DEFAULT_SETTINGS=1 SHOT_OUT=<dir> -- --log-file <t> \
#     --resolution 1920x1080 --path modern-iaf -s ../modern-iaf/tests/_f15i_cockpit_shot.gd [-- --hour 22]
extends "res://tests/test_mvp.gd"

const VIEWS := [
	["photo", -1.98, -4.41, 83.3],
	["ahead", 0.0, 0.0, 0.0],
	["up", 0.0, 10.0, 0.0],
	["arch", 0.0, 16.0, 60.0],
	["arch_l", -42.0, 8.0, 0.0],
	["arch_r", 42.0, 8.0, 0.0],
	["down", 0.0, -30.0, 0.0],
	["console_l", -50.0, -45.0, 0.0],
	["console_r", 50.0, -45.0, 0.0],
	["throttles", -30.0, -50.0, 60.0],
	["throttle", -50.0, -32.0, 34.0],
	["handles", -34.0, -26.0, 36.0],
	["panel_l", -42.0, -42.0, 40.0],
	["panel_r", 46.0, -44.0, 40.0],
	["stick", 0.0, -55.0, 70.0],
	["seat", -36.0, -56.0, 34.0],
	["standby", -14.0, -21.0, 16.0],
	["gear", -27.0, -27.0, 20.0],
	["wall_r", 85.0, -30.0, 0.0],
	["displays", 0.0, -24.0, 42.0],
	["ufc", 0.0, -4.0, 30.0],
	["hsi", 17.6, -11.5, 30.0],
	["emd", 16.5, -23.5, 20.0],
	["intake_l", -100.0, -30.0, 0.0],
	["wing_l", -142.0, -4.0, 60.0],
	["wing_r", 142.0, -4.0, 60.0],
	["rear", 165.0, -25.0, 80.0, Vector3(0.22, 0.12, -0.10) * 0.5],
]
const MISSION := "hatzerim_free"
const RAAM := 5  # the unit record f15i's number (modern-iaf/data/db/units/f15i.json)
## Another F-15's (_f15c_cockpit_shot.gd): the pictures' first name and its views.
var tag := "f15i"
var views := VIEWS
var unit := RAAM


func run() -> void:
	if DisplayServer.get_name() == "headless":
		check(false, "needs a window")
		return
	var size := OS.get_environment("SHOT_SIZE").split("x")
	if size.size() == 2:
		root.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
		root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
		root.content_scale_size = Vector2i(int(size[0]), int(size[1]))
	await require_data()
	fly_gd = load("res://flight/fly.gd")
	out = OS.get_temp_dir().path_join("modern-iaf-f15i-%d" % OS.get_process_id())
	settings().show_info = false
	var dir := OS.get_environment("SHOT_OUT")
	DirAccess.make_dir_recursive_absolute(dir)
	var night := "_night" if "--hour" in OS.get_cmdline_user_args() else ""
	var only := OS.get_environment("SHOT_ONLY").split(",", false)
	var s := settings()
	var mpd := OS.get_environment("SHOT_MPD")
	var cold := OS.get_environment("SHOT_COLD") != ""
	if cold:
		night += "_cold"
	var scramble := float(OS.get_environment("SHOT_SCRAMBLE"))
	var fc := {"flight": 2, "area": "desert", "home": "Hatzerim", "seed": 7, "start": "air"}
	if OS.get_environment("SHOT_SEED") != "":
		fc.seed = int(OS.get_environment("SHOT_SEED"))
	if scramble > 0.0:
		check(fly_gd.prepare_free(sim_mission(MISSION), fc), "the Scramble")
	var m: Dictionary = (
		s.mission_files_override[0].data
		if scramble > 0.0
		else s.load_json(s.assets_dir().path_join(MISSIONS).path_join(MISSION + ".json"))
	)
	for e in m.entities.items:
		if String(e.get("0x2bc", "")) == "Player1":
			e["0x2c6"] = unit
	fly_gd.set_jet(m)
	s.mission_files_override = [{"name": MISSION, "data": m}]
	if scramble > 0.0:
		s.free_combat = fc
	var tv: Node = await start_mission(int(m.sim.menu_id))
	s.mission_files_override = []
	tv.addon.out_dir = out
	Engine.time_scale = 1.0
	await fly(tv, 1.0)
	var c3d = tv.cockpit_3d
	check(c3d != null and c3d.find_child("JFS_HANDLE", true, false) != null, "the %s's 3D cockpit" % tag)
	if c3d == null:
		return
	for name in OS.get_environment("SHOT_HIDE").split(",", false):  # knock-outs, as _cockpit_sharp_shot.gd's
		for nd: Node in tv.find_children(name, "Node3D", true, false):
			nd.visible = false
			print("hidden ", nd.get_path())
	if only.is_empty() or "cold" in only:
		await _shot(tv, ["cold", -1.98, -4.41, 83.3], dir, night)
	if scramble > 0.0:
		await fly(tv, scramble)
		if OS.get_environment("SHOT_FACE") != "":
			await _face(tv, float(OS.get_environment("SHOT_FACE")) * 1000.0)
		if OS.get_environment("SHOT_HEADING") != "":
			_fly_from(
				tv, tv.world_to_scene(tv.weapons.own().pos), deg_to_rad(float(OS.get_environment("SHOT_HEADING")))
			)
			await fly(tv, 3.0)
	elif not cold:
		tv._press([200, 0, 0])  # Start engine: the whole start, the displays powered
		Engine.time_scale = 8.0
		await fly(tv, 90.0)
	Engine.time_scale = 1.0
	await fly(tv, 1.0)
	check(cold or tv.cockpit.power == 2, "powered after the start (%s)" % tv.cockpit.power)
	if mpd != "" and tv.cockpit.mpd != null:
		tv.cockpit.mpd.set_master(3)  # INST: the A/A radar, the ADI, the HSI
		if mpd == "menu":
			tv.cockpit.mfds[0].press(20)  # PB11: MENU 1
	if OS.get_environment("SHOT_MPCD") != "" and tv.cockpit.mpd != null:
		if OS.get_environment("SHOT_MPCD") == "menu":
			tv.cockpit.mfds[2].press(20)  # PB11: the MPCD's MENU 1 (every PB's legend)
		else:
			tv.cockpit.mpd.show(2, OS.get_environment("SHOT_MPCD"))  # a format on the MPCD (its top row's legends)
	if OS.get_environment("SHOT_UFC") == "menu":
		tv._command([250, 12, 0])
	for k in OS.get_environment("SHOT_UFC_KEYS").split(",", false):  # UFC keys by command 250's numbers
		tv._command([250, int(k), 0])
	if OS.get_environment("SHOT_CAUTIONS") != "":
		tv.flight.set_switch("gen_l", 0)
		tv._command([326, 2, 127])  # the bingo up to its top, 12,700 lb
		tv.flight.set_fuel(4000.0)  # 8,800 lb: under the bingo (BINGO FUEL)
		tv._command([326, 8, 0])  # yaw CAS OFF
		tv._command([326, 5, 1])  # the hook DOWN
		await fly(tv, 2.0)
		if OS.get_environment("SHOT_CAUTIONS") == "left":
			tv._command([327, 1, -1])
			tv.cockpit.dms(2)
			tv._command([327, 0, -1])
		await fly(tv, 1.0)
		print("cautions ", tv.flight.f15_cautions(), " ", tv.cockpit.mpd.state(1).cautions)
	if OS.get_environment("SHOT_ADF") != "":
		for k in [13, 32]:  # UHF 1's submenu, PB2: ADF on (preset 1, Ramon's tower; docs/f15i.md §4.4)
			tv._command([250, k, 0])
	if OS.get_environment("SHOT_FIRE_TEST") != "":
		c3d.switches["f15i/fire/ext"] = -1.0
	var held := OS.get_environment("SHOT_STICK").split(",", false)
	if held.size() == 2:
		tv.scripted_stick = Vector2(float(held[0]), float(held[1]))
		night += "_stick%s_%s" % [held[0], held[1]]
		await fly(tv, 2.0)  # the surfaces' ramps
	if OS.get_environment("SHOT_CANOPY") != "":
		tv.aircraft.canopy_open = 1.0  # the flight model takes it (sim_flight.gd _canopy_pull)
		night += "_open"
	for v in views:
		if only.is_empty() or v[0] in only:
			if OS.get_environment("SHOT_TEWS_TEST") != "":  # the threat display's SYS TEST pattern
				tv.weapons.ews.twd_button(4)
			await _shot(tv, v, dir, night)
	if OS.get_environment("SHOT_PROBE") != "":
		await _probe(tv, dir)
	if not cold:
		await _gens(tv)


func _face(tv: Node, dist: float) -> void:
	var own: Vector3 = tv.weapons.own().pos
	var foes: Array = tv.weapons._units().filter(
		func(u: Dictionary) -> bool:
			return u.hostile and int(u.klass) in tv.weapons.ews.AIRCRAFT and u.vel.length() > 120.0
	)
	check(not foes.is_empty(), "an enemy aircraft to face")
	if foes.is_empty():
		return
	foes.sort_custom(func(a, b): return a.pos.distance_to(own) < b.pos.distance_to(own))
	var foe: Vector3 = foes[0].pos
	var way := -Vector3(foes[0].vel.x, foes[0].vel.y, 0.0).normalized()  # nose to nose
	print("facing ", foes[0].key, " at ", foe, " of ", foes.size())
	var h := atan2(way.x, way.y)
	_fly_from(tv, tv.world_to_scene(foe - way * dist), h)
	await fly(tv, 8.0)  # the radar's sweeps over it


## The jet in level flight from `at` (the scene's) on the heading `h` (rad).
func _fly_from(tv: Node, at: Vector3, h: float) -> void:
	var vel := Vector3(sin(h), 0, -cos(h)) * 247.0
	tv.flight.start(settings().own_dir(), tv.player.fm_section, at, Vector3(0, 0, rad_to_deg(h)), vel, airborne_flags())


## SHOT_PROBE=1: the main panel's light, printed, and the photo view again with each term knocked out (its emitted day
## fill, the ambient light, the sun): photo_no_fill, photo_no_ambient, photo_no_sun.
func _probe(tv: Node, dir: String) -> void:
	var c3d = tv.cockpit_3d
	var sun: DirectionalLight3D = c3d._sun
	print("PROBE sun ", sun.light_color, " x ", sun.light_energy)
	var env: Environment = tv.cockpit_origin.viewport.world_3d.environment
	print(
		"PROBE ambient ",
		env.ambient_light_source,
		" ",
		env.ambient_light_color,
		" x ",
		env.ambient_light_energy,
		" sky ",
		env.ambient_light_sky_contribution,
		" tonemap ",
		env.tonemap_mode
	)
	var face: BaseMaterial3D = null
	for m in c3d._night_mats:
		if m.resource_name == "cockpit_baked":
			face = m
	print("PROBE face albedo ", face.albedo_color, " emission ", face.emission, " op ", face.emission_operator)
	var e := face.emission
	face.emission = Color.BLACK
	await _shot(tv, ["photo_no_fill", -1.98, -4.41, 83.3], dir, "")
	face.emission = e
	var amb := env.ambient_light_energy
	env.ambient_light_energy = 0.0
	await _shot(tv, ["photo_no_ambient", -1.98, -4.41, 83.3], dir, "")
	env.ambient_light_energy = amb
	var se := sun.light_energy
	sun.visible = false
	await _shot(tv, ["photo_no_sun", -1.98, -4.41, 83.3], dir, "")
	sun.visible = true
	sun.light_energy = se


## The checklist's main power step is the generator switches: one OFF keeps it, both OFF undo it, one back ON does it.
func _gens(tv: Node) -> void:
	var cl = tv.cockpit_3d.clickable
	var rec := {}
	for e in cl._controls:
		rec[String(e[0].name)] = e[1]
	cl.put(rec.GEN_L, 0.0)
	await fly(tv, 0.5)
	check(tv.flight.start_on("main_power"), "GEN L off, GEN R on: main power kept")
	cl.put(rec.GEN_R, 0.0)
	await fly(tv, 0.5)
	check(not tv.flight.start_on("main_power"), "both generators off: main power off")
	cl.put(rec.GEN_L, 1.0)
	await fly(tv, 0.5)
	check(tv.flight.start_on("main_power"), "GEN L back on: main power on")


## The photo's camera off the eye (tools/f15i/panel r_p1.json: glTF x -0.0125, y +0.009, z +0.029 m), in the
## cockpit-view model's frame (half size): at the eye, the HUD's frame, 0.5 m ahead, drew 30 px (of 950) high in P1's
## frame.
const PHOTO_LEAN := Vector3(-0.0125, 0.009, 0.029) * 0.5


func _shot(tv: Node, v: Array, dir: String, night: String) -> void:
	tv.views.lean_to = PHOTO_LEAN if String(v[0]).begins_with("photo") or v[0] == "cold" else null
	if v.size() > 4:  # a view with its own camera place
		tv.views.lean_to = v[4]
	var cp = tv.cockpit
	cp.focal_3d = cp.get_viewport_rect().size.x / 2.0 / tan(deg_to_rad(v[3]) / 2.0) if v[3] > 0.0 else 0.0
	tv.views.snap = Vector2(deg_to_rad(v[1]), deg_to_rad(v[2]))
	await fly(tv, 0.6)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(dir.path_join("%s_%s%s.png" % [tag, v[0], night]))
	print("SHOT ", v[0], night, " canopy ", tv.aircraft.canopy_open)
