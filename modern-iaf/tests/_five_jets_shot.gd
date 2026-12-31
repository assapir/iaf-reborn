# Dev helper (not run by tools/test.sh): staged outside pictures of several jets at once, for sharing (Twitter, the
# site): any of the five flyable jets with a real load each, posed round a point over the map in the flight's own world
# (its ground, water, sky, clouds, lights) with every setting on (pref_choices "everything"), seen by a free camera.
# The flight is a Scramble start, held; the player's own jet and wingman are hidden. The set in use is
# five_jets_scenes.json, rendered and graded by tools/five_jets.sh. SCENES: a JSON file, a list of
#   {name, at: [E, N] (UTM 36N, m), agl (m; or alt, m above sea level), heading (deg), day (of year), hour (local),
#   host (HOSTS), clouds, night (the jets' lights on), ground (parked on the ground, gear down), settle (frames),
#   taxi_lights (false: the airbases' blue taxiway lights off), gpu (frames: each view's GPU time over them is printed),
#   mps + fly_s + flares {every (s), from: [jet indexes], start (s)}: the jets fly on for fly_s s releasing flares,
#   tanker (kc46, reem: at the point, the player's F-15I on its boom; the other jets are placed from the tanker),
#   jets: [{unit, load: a ready-made load's id or {station: weapon}, p: [right, up, forward] (m), roll, pitch, turn
#     (deg), burner (0 to 2), glow (a lamp of this energy staged in each flame, lighting the jet: the game's flames
#     cast no light), flood (the tail floods' knob, 0 to 1),
#     lamp (1 landing, -1 taxi), canopy, gear (0 down to 1 up) and nose_gear (the nose leg's own, a take-off's legs
#     fold at their own pace), marks: {name: point of the model (m)}: their places in the picture are printed,
#     lights: the position lights alone on, by day too, at this level (0 to 1), inlet_only: of them the intake's}],
#   views: [{name, eye: [right, up, forward], at: [...], fov (vertical, deg), near (the camera's near plane, m, 0.5:
#     farther, up to the first thing seen, sharpens the jets' shadows), sky ([x, z] m: the clouds' drift, which picks
#     the clouds over the place), ev (the exposure, x), hour and place ([E, N]), burner and night (in place of the
#     jets' and the scene's), pan: {n, m, toward (deg)}: n
#     pictures <name>_<view>_000.png … of an exposure in
#     which the first jet flies m metres toward that heading, the camera standing and following it}]}
# Writes SHOT_DIR/<name>_<view>.png at the window's size. A real render (tools/five_jets.sh has the whole command).
extends "res://../tests/godot/base.gd"

const TimeOfDay := preload("res://shared/terrain/time_of_day.gd")
const FLARE := 550
## The full trees' reach (m): the long lens shows the light model's six sides at the game's 250 m.
const TREES_NEAR_M := 1400.0
## The flight's own (hidden) jet: its Scramble mission and base.
const HOSTS := {
	"f15i": ["f15i", "hatzerim_free", "Hatzerim"],
	"f16d": ["f16d", "ramat_david_free", "Ramat David"],
	"f35i": ["f35i", "nevatim_free", "Nevatim"],
	"f16i": ["f16i", "ramon_free", "Ramon"],
	"f15c": ["f15c", "tel_nof_free", "Tel Nof"],
}

var tv: Node
var _s: Dictionary
var _jets: Array = []  # [model, its record]
var _view: Dictionary = {}
var _h := 0.0  # the formation's heading, rad
var _tk: Node
var _moved := Vector3.ZERO  # the pan: the jets' way from its middle (scene)


func run() -> void:
	if DisplayServer.get_name() == "headless":
		check(false, "needs a window")
		return
	await require_data()
	var s := settings()
	var pc: Dictionary = load("res://shared/util/pref_choices.gd").preset("everything")
	for k in pc:
		s.set(k, pc[k])
	s.show_info = false
	s.language = "en"
	s.invulnerable = true
	var scenery: GDScript = load("res://shared/terrain/scenery.gd")
	scenery.foliage_near = TREES_NEAR_M
	scenery.reset_trees()
	RenderingServer.frame_pre_draw.connect(_pre_draw)
	process_frame.connect(_no_watchdog)
	for sc: Dictionary in JSON.parse_string(FileAccess.get_file_as_string(OS.get_environment("SCENES"))):
		await _scene(sc)
	RenderingServer.frame_pre_draw.disconnect(_pre_draw)


func _scene(sc: Dictionary) -> void:
	var s := settings()
	_s = sc
	_h = deg_to_rad(float(sc.heading))
	change_scene_to_file("res://main.tscn")
	await frames(5)
	_jets = []
	for j: Dictionary in sc.jets:
		_jets.append([_model(j), j])
	s.clouds = sc.get("clouds", "volumetric")
	var tanker: bool = sc.has("tanker")
	var host: Array = HOSTS["f15i" if tanker else str(sc.get("host", "f15i"))]
	s.set_jet(_airframe(host[0]))
	s.sim_jet = host[0]
	var home: String = host[2]
	var id := sim_mission(host[1])
	var fc := {
		"flight": 1,
		"home": home,
		"area": "desert",
		"seed": 7,
		"start": "air",
		"year": 2026,
		"start_day": int(sc.day),
		"start_min": int(float(sc.hour) * 60.0)
	}
	check(load("res://flight/fly.gd").prepare_free(id, fc), "the start set up")
	s.free_combat = fc
	seed(int(sc.get("seed", 7)))
	tv = await start_mission(id)
	s.mission_files_override = []
	tv.addon.rules = {}
	tv.fm_stopped = true
	tv.gear_down = false
	tv.in_cockpit = false
	tv._apply_view()
	for m in _jets:
		tv.add_child(m[0])
	var at := Vector3(float(sc.at[0]), float(sc.at[1]), float(sc.get("alt", 3000.0)))
	tv.rig.position = tv.world_to_scene(at)
	tv.rig.basis = Basis.from_euler(Vector3(0, -_h, 0))
	_view = sc.views[0]
	await frames(20)
	await ground_streamed(tv, 120000, 30)
	if not sc.has("alt"):
		var g = tv.terrain.height_at(tv.rig.position)
		tv.rig.position.y = (float(g) if g != null else 0.0) + float(sc.get("agl", 0.0))
	if tanker:
		await _on_boom(at)
	await frames(20)
	await ground_streamed(tv, 120000, 30)
	var t0 := Time.get_ticks_msec()
	while (
		tv.get("_city_lights") != null
		and tv._city_lights.visible
		and tv._city_lights._blocks.values().any(func(b): return b.asking)
		and Time.get_ticks_msec() - t0 < 120000
	):
		await frames(10)
	print(
		(
			"SCENE %s ground %s sun az %.0f el %s shadows %s lux %.2f"
			% [
				sc.name,
				tv.terrain.height_at(tv.rig.position),
				tv._tod_sun.sun_az,
				TimeOfDay.real_sun_at(tv.time_of_day()),
				tv._tod_sun.shadows,
				tv.scene_lux
			]
		)
	)
	if sc.has("fly_s"):
		await _fly_on()
		paused = true  # as the game's own pause: the smoke does not age during the shots
	tv.frozen = true
	if not sc.get("taxi_lights", true) and tv.get("_airbase_lights") != null:
		_taxi_lights_off()
	var dir := OS.get_environment("SHOT_DIR")
	DirAccess.make_dir_recursive_absolute(dir)
	for v: Dictionary in sc.views:
		_view = v
		if v.has("hour"):
			tv.runtime.misc["0x460"] = float(v.hour) * 3600.0 - tv.runtime.now
		if v.has("place"):
			var q: Vector3 = tv.world_to_scene(Vector3(v.place[0], v.place[1], 0))
			var h = tv.terrain.height_at(q)
			tv.rig.position = Vector3(q.x, (float(h) if h != null else 0.0) + float(sc.get("agl", 0.0)), q.z)
		if v.has("sky") and tv.vclouds != null:
			tv.vclouds._wind = Vector3(v.sky[0], 0, v.sky[1]) - tv.vclouds.shift
		await frames(10)
		if not paused:
			await ground_streamed(tv, 60000, 10)
		await frames(int(sc.get("settle", 40)))
		if sc.has("gpu"):
			await _gpu(v.name, int(sc.gpu))
		if not v.has("pan"):
			await save_shot(dir.path_join("%s_%s.png" % [sc.name, v.name]))
			_marks()
			continue
		var to := deg_to_rad(float(v.pan.toward))
		for i in int(v.pan.n):
			_moved = Vector3(sin(to), 0, -cos(to)) * float(v.pan.m) * ((i + 0.5) / float(v.pan.n) - 0.5)
			await frames(2)
			await save_shot(dir.path_join("%s_%s_%03d.png" % [sc.name, v.name, i]))
			_marks()
		_moved = Vector3.ZERO
	paused = false
	_view = {}
	_tk = null
	tv.queue_free()
	await frames(3)


## Where the first jet's `marks` lie in the picture (its width = 1).
func _marks() -> void:
	var w := root.get_visible_rect().size.x
	for k: String in _jets[0][1].get("marks", {}):
		var p: Array = _jets[0][1].marks[k]
		var q: Vector2 = tv.chase.unproject_position(
			_jets[0][0].root_frame.global_transform * Vector3(p[0], p[1], p[2])
		)
		print("MARK %s %.5f %.5f" % [k, q.x / w, q.y / w])


## The jets flown straight on for fly_s s (the smoke of their flares needs the sim's clock), flares behind them.
func _fly_on() -> void:
	var fl: Dictionary = _s.get("flares", {})
	var t := 0.0
	var next := 0.0
	var fwd := Vector3(sin(_h), 0, -cos(_h))
	var mps := float(_s.mps)
	while t < float(_s.fly_s):
		var was: float = tv._sim_time
		await process_frame
		var dt: float = tv._sim_time - was
		t += dt
		tv.rig.position += fwd * mps * dt
		if fl.is_empty() or t < float(fl.get("start", 0.0)) or t < next:
			continue
		next = t + float(fl.every)
		for i in fl.from:
			var x := _pose(_jets[int(i)][1])
			var o := {"pos": tv.scene_to_world(x.origin)}
			o.fwd = _w(-x.basis.z)
			o.right = _w(x.basis.x)
			o.up = _w(x.basis.y)
			o.vel = _w(fwd * mps)
			var p0: Vector3 = tv.scene_to_world(x * Vector3(0, -1.0, 4.0))
			tv.weapons.release_decoy(FLARE, p0, o, "shot%d" % i, false, 1.0)


## A scene direction in the world's axes (east, north, up).
func _w(d: Vector3) -> Vector3:
	return Vector3(d.x, -d.z, d.y)


## The tanker at the point, the player's Ra'am held on its stations until the boom is latched (_refuel_shot.gd).
func _on_boom(at: Vector3) -> void:
	_tk = load("res://shared/ai/tanker.gd").place(tv, str(_s.tanker), at, float(_s.heading))
	await frames(60)
	tv.flight.set_fuel(float(tv.flight.state().internal_fuel_kg) * 0.3)
	_tk.request(_tk._player_id())
	tv._command([296, 1, 0])  # the door open
	var rc: Vector3 = tv.receptacle()
	_tk.test_player_state = func(dt: float): return _held(rc, dt)
	var t0: float = tv._sim_time
	while not _tk.in_contact() and tv._sim_time - t0 < 180.0:
		await process_frame
	check(_tk.in_contact(), "on the boom (%s)" % [_tk.said])


func _held(rc: Vector3, dt: float) -> Dictionary:
	var st: Dictionary = _tk.tk.station(_tk._player_id())
	var p: Dictionary = _tk.tk.pose()
	var fwd: Vector3 = Vector3(p.forward.x, 0.0, p.forward.z).normalized()
	var right: Vector3 = fwd.cross(Vector3.UP)
	var centre: Vector3 = st.get("at", p.position) + p.velocity * dt
	if String(st.get("kind", "")) == "receptacle":
		centre -= fwd * rc.x + right * rc.y + Vector3.UP * rc.z
	tv.rig.position = centre
	tv.rig.basis = Basis(right, Vector3.UP, -fwd)
	return {"position": centre, "velocity": p.velocity, "forward": fwd, "right": right, "up": Vector3.UP}


## The formation's frame in the scene: right, up, back about the point (the tanker with one).
func _base() -> Transform3D:
	if _tk != null:
		var p: Dictionary = _tk.tk.pose()
		return Transform3D(Basis(p.right, p.up, -p.forward), p.position)
	return Transform3D(Basis.from_euler(Vector3(0, -_h, 0)), tv.rig.position)


## Jet `j`'s place in the scene; parked (`ground`): on its wheels on the ground under it.
func _pose(j: Dictionary) -> Transform3D:
	var b := _base()
	var x := Transform3D(b.basis, b * Vector3(j.p[0], j.p[1], -j.p[2]) + _moved)
	var turn := Vector3(
		deg_to_rad(float(j.get("pitch", 0.0))),
		-deg_to_rad(float(j.get("turn", 0.0))),
		-deg_to_rad(float(j.get("roll", 0.0)))
	)
	x.basis = x.basis * Basis.from_euler(turn, EULER_ORDER_YXZ)
	return x


## At 5760x3240 on a loaded machine the ground can take longer than the loading screen's watchdog (STUCK_MS) waits.
func _no_watchdog() -> void:
	var l = current_scene.get("_loading") if current_scene != null else null
	if is_instance_valid(l) and l.get_child_count() > 0 and l.get_child(0).get("_moved_at") != null:
		l.get_child(0)._moved_at = Time.get_ticks_msec()


func _pre_draw() -> void:
	if _view.is_empty() or not is_instance_valid(tv) or tv.get("chase") == null:
		return
	for c in tv.get_children():
		if c is CanvasLayer:
			c.visible = false
	tv.addon.ui.visible = false
	tv.aircraft.visible = _tk != null
	for e in tv.runtime.entities.values():
		if int(e.get("klass", -1)) == 1 and not e.player and e.get("node") != null and not e.get("tanker", false):
			e.node.visible = false
	for m in _jets:
		var n: Node3D = m[0]
		var j: Dictionary = m[1]
		if not n.is_inside_tree():
			continue
		if j.has("nose_gear"):
			n.update(_input(j).merged({"gear": float(j.nose_gear) * 1.569}, true), 0.0)
			var leg: Transform3D = n.part_node("LdgF").transform
			n.update(_input(j), 1.0 / 30.0)
			n.part_node("LdgF").transform = leg
		else:
			n.update(_input(j), 1.0 / 30.0)
		for l in n._lights:
			if l.name == "NavLights" and not _night():
				l.visible = not j.get("inlet_only", false)
		var x := _pose(j)
		if _s.get("ground", false):
			var g = tv.terrain.height_at(x.origin)
			var foot := (n.find_child("height", true, false) as Node3D).position.y
			x.origin.y = (float(g) if g != null else 0.0) - foot
		n.transform = x
	var b := _base()
	var eye: Vector3 = tv.global_transform * (b * Vector3(_view.eye[0], _view.eye[1], -_view.eye[2]))
	var at: Vector3 = tv.global_transform * (b * Vector3(_view.at[0], _view.at[1], -_view.at[2]) + _moved)
	var xf := Transform3D(Basis.looking_at(at - eye, Vector3.UP), eye)
	(tv.get_node("WorldEnvironment") as WorldEnvironment).environment.tonemap_exposure = float(_view.get("ev", 1.0))
	var cam: Camera3D = tv.chase
	cam.global_transform = xf
	RenderingServer.camera_set_transform(cam.get_camera_rid(), xf)
	cam.set_perspective(float(_view.fov), float(_view.get("near", 0.5)), 150000.0)
	# The sun's shadow splits for this camera, not the chase view's: the long lens sees the jets from 100 m and more.
	tv._shadow_fit(false, [tv.to_local(eye), tv.to_local(at)])
	tv._update_time_of_day(cam)  # the twilight horizon follows the camera's heading: this one's, not the chase view's


## The built airbases' light points without the blue ones.
func _taxi_lights_off() -> void:
	for mi: MeshInstance3D in tv._airbase_lights.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null or mi.mesh.get_surface_count() == 0:
			continue
		var a: Array = mi.mesh.surface_get_arrays(0)
		if a[Mesh.ARRAY_COLOR] == null:
			continue
		var at := PackedVector3Array()
		var cols := PackedColorArray()
		var uvs := PackedVector2Array()
		for i in a[Mesh.ARRAY_VERTEX].size():
			var c: Color = a[Mesh.ARRAY_COLOR][i]
			if c.b <= c.r:
				at.append(a[Mesh.ARRAY_VERTEX][i])
				cols.append(c)
				if a[Mesh.ARRAY_TEX_UV] != null:
					uvs.append(a[Mesh.ARRAY_TEX_UV][i])
		mi.mesh = load("res://shared/terrain/night_lights.gd").point_mesh(at, cols, uvs) if not at.is_empty() else null
	for n: Node3D in tv._airbase_lights.find_children("*", "MultiMeshInstance3D", true, false):
		n.visible = false  # the lamps' posts and pools


## The view's GPU time over `n` frames (ms), the median.
func _gpu(view: String, n: int) -> void:
	var vp := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	await frames(5)
	var ms: Array[float] = []
	for i in n:
		await process_frame
		ms.append(RenderingServer.viewport_get_measured_render_time_gpu(vp))
	RenderingServer.viewport_set_measure_render_time(vp, false)
	ms.sort()
	print("GPU %s %.2f ms" % [view, ms[n >> 1]])


func _night() -> bool:
	return _view.get("night", _s.get("night", false))


func _input(j: Dictionary) -> Dictionary:
	var parked: bool = _s.get("ground", false)
	var i := {
		"gear_down": parked,
		"on_ground": parked,
		"rpm": 0.0 if parked else 0.95,
		"afterburner": int(_view.get("burner", j.get("burner", 0))),
		"stick_x": float(j.get("stick_x", 0.0)),
		"stick_y": float(j.get("stick_y", 0.0)),
	}
	if j.has("gear"):
		i.gear = float(j.gear) * 1.569
	if _night() or j.has("lights"):
		i.ext_lights = {
			"wing": float(j.get("lights", 1.0)),
			"flash": false,
			"anti_coll": true,
			"strobe": not j.has("lights"),
			"form": 0.0 if j.has("lights") else 1.0,
			"flood": float(j.get("flood", 1.0)),
			"land": int(j.get("lamp", 0)),
			"form_tips": 0.0 if j.has("lights") else 1.0,
			"fuselage": 0.0 if j.has("lights") else 1.0,
			"ar": 0.0
		}
		if not str(j.unit).begins_with("f16"):
			i.ext_lights.land_only = true
			var spots = settings().airframe_def(_airframe(j.unit)).get("exterior_lights")
			i.ext_lights.spots = spots if spots != null else {}
	return i


func _airframe(unit: String) -> String:
	return settings().load_json("res://data/db/units/%s.json" % unit).airframe


## The Hangar's jet (turntable.gd: its own number, its load hung) taken off the turntable.
func _model(j: Dictionary) -> Node3D:
	var s := settings()
	var unit: String = j.unit
	var af := _airframe(unit)
	s.set_jet(af)
	var plane := str(s.load_json("res://shared/extra/planes/%s/airframe.json" % af).get("base", af))
	plane = str(s.airframe_def(af).get("plane", plane))
	var lo = j.get("load", {})
	if lo is String:
		for p in s.load_json("res://data/db/units/%s.json" % unit).real_loadouts:
			if p.id == lo:
				lo = p.stations
				break
	var tt: Control = load("res://shared/aircraft/turntable.gd").new()
	var stores: Dictionary = current_scene.jet_stores({"unit": unit}, JSON.stringify(lo))
	check(tt.show_jet(plane, stores), "%s (%s) with %s" % [unit, plane, stores])
	var m: Node3D = tt._model
	m.get_parent().remove_child(m)
	tt.free()
	if _s.get("ground", false):  # the speedbrake lever moved to shut
		m.update({"gear_down": true, "on_ground": true, "brakes": true}, 0.0)
		m.update({"gear_down": true, "on_ground": true}, 0.0)
		m.settle()
	else:  # made parked: its levers moved to flight, the ramps run out
		m.update({"gear_down": true, "flaps": 1.0, "brakes": true, "on_ground": true}, 0.0)
		m.update({}, 0.0)
		m.settle()
		m.sit = 0.0
	for f in m.flames if j.has("glow") else []:
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.55, 0.25)
		l.light_energy = float(j.glow)
		l.light_specular = 0.0
		l.shadow_enabled = true
		l.omni_range = 25.0
		l.position.z = 5.0
		f.add_child(l)
	m.canopy_open = float(j.get("canopy", 0.0))
	return m
