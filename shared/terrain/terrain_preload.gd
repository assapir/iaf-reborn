# Loads the ground around the player's start while the briefing / TSD / Arming screens are open
# (front_end.gd), so Fly starts almost at once: the flight's terrain adopts what was decoded
# (terrain.gd adopt()). One terrain node that draws nothing, under the scene tree's root (it
# survives the scene change); it keeps only what the flight itself would load there (same quadtree
# and eviction), and is freed when the flight takes it or the player leaves the mission screens.
extends RefCounted

const Terrain := preload("res://shared/terrain/terrain.gd")
const GroundTextures := preload("res://shared/terrain/ground_textures.gd")

## The preload's decode tasks at once (the flight's terrain runs 4).
const MENU_JOBS := 2

static var _terrain: Node3D = null
static var _focus: Node3D = null
static var _target := Vector3(INF, INF, INF)
## The flight scene, loaded on a loader thread meanwhile (its scripts and resources: ~0.9 s that froze Fly's frame).
const SCENE := "res://shared/terrain/terrain_view.tscn"


## Loads around engine world `world` (X east, Y north, altitude m); a new target re-aims the same
## node (already decoded textures are kept, the old area's are evicted as unused).
static func target(tree: SceneTree, world: Vector3, flight := 0) -> void:
	GroundTextures.preload_async()  # the Ground textures, decoded meanwhile on a worker thread
	preload_scene()
	_flight = flight
	if world == _target and _alive():
		return
	if not _alive():
		_focus = Node3D.new()
		_focus.name = "TerrainPreloadFocus"
		_terrain = Terrain.new()
		_terrain.name = "TerrainPreload"
		_terrain.draw_nodes = false
		# The menus keep their frame rate (docs/rendering.md §1.5): MENU_JOBS decode tasks at once.
		_terrain.max_jobs = MENU_JOBS
		_terrain.focus = _focus
		# Its node lists and meshes on a worker thread; poll() puts it in the tree once they are made.
		_prepare_task = WorkerThreadPool.add_task(_terrain.prepare, true, "terrain prepare")
		_tree = tree
	_target = world
	_script("res://shared/terrain/airbases.gd").make_ahead(Vector2(world.x, world.y))  # its parked jets
	_terrain.world_origin = Vector2(world.x, world.y)
	_focus.position = Vector3(0, world.z, 0)
	_terrain._last_focus = Vector3(INF, INF, INF)  # re-choose now


static var _prepare_task := -1
static var _tree: SceneTree = null


## Waits for a prepare() still running, without adding its terrain. At exit (Settings, see Gltf.finish_ahead).
static func finish_prepare() -> void:
	if _prepare_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_prepare_task)
		_prepare_task = -1
	for e in _dropped:
		if e[2] >= 0:
			WorkerThreadPool.wait_for_task_completion(e[2])
		for n: Node in [e[0], e[1]]:
			if n.get_parent() == null:  # in the tree it goes with the tree
				n.free()
	_dropped.clear()


## Terrains dropped while their tasks still ran: [terrain, focus, prepare task (-1: done)]. On a first start those stand
## behind the shader compiles: leaving a mission page waited 5-8 s for them in one frame (docs/rendering.md §1.6). They
## go here, called every menu frame, once their tasks have ended.
static var _dropped: Array = []


static func _free_dropped() -> void:
	for e in _dropped.duplicate():
		if e[2] >= 0 and WorkerThreadPool.is_task_completed(e[2]):
			WorkerThreadPool.wait_for_task_completion(e[2])
			e[2] = -1
		if e[2] < 0 and e[0].let_go():
			_dropped.erase(e)
			e[0].free()
			e[1].free()


## Waits for the terrain's prepare() and adds it (and its focus) to the tree.
static func _enter_tree() -> void:
	if _prepare_task < 0:
		return
	WorkerThreadPool.wait_for_task_completion(_prepare_task)
	_prepare_task = -1
	if _alive():
		_tree.root.add_child(_focus)
		_tree.root.add_child(_terrain)


## Every frame of the mission screens: once the flight scene is loaded (its scripts compiled on the loader thread),
## prefetch_flight() for the chosen flight.
static var _flight := 0


## Both front ends' driver, called each frame while their menus draw (and the shader warm-up's, ShaderWarmup.poll):
## `key` = (mission, flight) the mission screens show, mission -1 when none is open; `last` = the key of the caller's
## previous call (its own, (-1, -1) at first). A new key re-aims the preload at that flight's start and preloads the
## models' packs (`ready`, optional, runs first with the mission id and false stops it); -1 stops it. Returns the key
## to pass back as `last`.
static func follow(tree: SceneTree, last: Vector2i, key: Vector2i, ready := Callable()) -> Vector2i:
	_script("res://shared/util/shader_warmup.gd").poll(tree)  # the flight's shaders, compiled meanwhile
	_free_dropped()
	if key.x < 0:
		key = Vector2i(-1, -1)
	if key != last:
		var began := Time.get_ticks_msec()
		if key.x < 0 or (ready.is_valid() and not ready.call(key.x)):
			stop()
			return key
		var w = _script("res://shared/mission/mission_runtime.gd").player_start(key.x, key.y)
		if w != null:
			target(tree, w, key.y)
		_script("res://shared/util/model_detail.gd").preload_packs()  # Model detail's textures, off the main thread
		Settings.ran("mission preload", began)
	if key.x >= 0:
		poll()  # the flight's first-frame art and models, once its scene has loaded
	return key


static func poll() -> void:
	if _prepare_task >= 0 and WorkerThreadPool.is_task_completed(_prepare_task):
		_enter_tree()
	if ResourceLoader.load_threaded_get_status(SCENE) == ResourceLoader.THREAD_LOAD_LOADED:
		prefetch_flight(Settings.mission_id, _flight)


## Starts loading the flight scene on a loader thread (once; scene() takes it).
static func preload_scene() -> void:
	if ResourceLoader.load_threaded_get_status(SCENE) == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
		ResourceLoader.load_threaded_request(SCENE)


## Decodes on worker threads what the flight scene's first frame reads (once per mission, flight and jet): the loading
## screen's art, the cockpit art (the scene's default cockpit, which it loads at once, and the player's jet's), the
## player's jet model and its cockpit-view model; and parses the mission's unit models (mission_models). What the
## flight then takes differently is read there as before; a new choice drops the parses nobody took.
## Its scripts load here: after preload_scene()'s load, they are in the cache.
static var _prefetched := Vector3i(-1, -1, -1)


static func prefetch_flight(id: int, flight := 0) -> void:
	var key := Vector3i(id, flight, Settings.jet_id)
	if _prefetched == key:
		return
	_prefetched = key
	var began := Time.get_ticks_msec()
	# the flight's pipelines for its anti-aliasing
	_script("res://shared/terrain/render_options.gd").sync_pipeline_samples()
	_script("res://shared/terrain/ground_roads.gd").open_ahead()  # Roads Detailed's layer, on a worker thread
	Settings.load_ahead(Settings.flight_addon_script())
	var MissionRuntime: GDScript = load("res://shared/mission/mission_runtime.gd")
	var PlayerAircraft: GDScript = load("res://shared/aircraft/player_aircraft.gd")
	var aircraft_model := _script("res://shared/aircraft/aircraft_model.gd")
	var gltf := _script("res://shared/util/gltf.gd")
	# The flight's OBJECT DETAIL level (terrain_view.gd), so the parses set their materials for it.
	gltf.object_level = gltf.detail_level(float(Settings.object_detail))
	var Cockpit: GDScript = load("res://shared/cockpit/cockpit.gd")
	load(Settings.loading_screen_scene()).prefetch()
	var default_cockpit: String = Cockpit.default_dir()
	var files: Array = MissionRuntime.mission_files(id) if id >= 0 else []
	var obj := {}
	var models := []
	var pf := {}
	var bdb := {}
	if not files.is_empty() and not files[0].data.is_empty():
		pf = MissionRuntime.player_flight(files[0].data, flight)
		bdb = MissionRuntime.load_bdb(files[0].data)
		obj = MissionRuntime.bdb_objects(bdb).get(int(pf.get("entity", {}).get("0x2c6", -1)), {})
		models = mission_models(files, bdb)
	# As terrain_view.gd _choose_player.
	var jet := int(obj.get("0x5b4", PlayerAircraft.FALLBACK))
	if Settings.jet_id >= 0 and PlayerAircraft.jet_type(Settings.jet_id) >= 0:
		jet = PlayerAircraft.jet_type(Settings.jet_id)
	# The stores on the jet (terrain_view.gd _setup_weapons): another jet than the mission's carries its own load.
	if not bdb.is_empty():
		var ent: Dictionary = pf.get("entity", {})
		var own := obj
		if obj.is_empty() or int(obj.get("0x5b4", -1)) != jet:
			own = PlayerAircraft.object_for(jet, bdb)
			ent = {}
		models.append_array(
			_script("res://shared/weapons/player_weapons.gd").store_models(ent, own, bdb, int(pf.get("flight", 0)))
		)
	var p: Dictionary = PlayerAircraft.profile(jet)
	Cockpit.prefetch_art([default_cockpit] if p.cockpit_dir == default_cockpit else [default_cockpit, p.cockpit_dir])
	# The effects' art the build reads: the cloud layer, the trails, the flares and chaff, the afterburner flame.
	if Settings.textured_sky:
		_script("res://shared/terrain/cloud_layer.gd").prefetch()
	if Settings.smoke_trails:
		_script("res://shared/mission/trails.gd").prefetch()
	_script("res://shared/weapons/decoy_fx.gd").prefetch()
	_script("res://shared/aircraft/afterburner.gd").prefetch()
	# The player's jet first: the flight's build opens it (the pool runs the tasks in order).
	var d: Dictionary = aircraft_model.load_descriptor(p.plane)
	if not d.is_empty():
		models.push_front(_jet_model(p.plane, d))
	# The cockpit-view model: an extra plane's, else the install's (terrain_view.gd _spawn_player); none in the F-16's
	# 3D cockpit (the detailed F-16's cut model).
	var extra_bc: String = Settings.readable(aircraft_model.EXTRA_DIR).path_join(p.plane).path_join(
		p.plane + "_bc.gltf"
	)
	if not _script("res://shared/cockpit/cockpit3d.gd").in_cut_model(jet, p.cockpit_dir):
		models.push_front(
			(
				extra_bc
				if FileAccess.file_exists(extra_bc)
				else gltf.objects_path("controllableplanes/%s/%s_bc.gltf" % [p.plane, p.plane])
			)
		)
	# An extra plane's borrowed parts (the F-35I's pilot): the original's file itself, also with a detailed stand-in.
	var borrowed: Array = aircraft_model.borrowed_models(d) if not d.is_empty() else []
	# The 3D cockpit and its pilot's body (cockpit3d.gd setup), opened as files.
	var c3d: String = _script("res://shared/cockpit/cockpit3d.gd").model_for(jet)
	if c3d != "":
		borrowed.append(c3d)
		var light: String = _script("res://shared/cockpit/cockpit3d.gd").light_file(c3d)
		if light != "":
			_script("res://shared/util/img.gd").prefetch(light)
		var body: String = Settings.cockpit_pilot_body_file(c3d)
		if body != "":
			borrowed.append(body)
	gltf.drop_ahead(models + borrowed)  # the last choice's
	gltf.parse_ahead(models)
	for b in borrowed:
		gltf.parse_file_ahead(b)
	Settings.ran("flight prefetch", began)


## The full paths of the models the flight's spawn draws (terrain_view.gd _spawn_mission_objects, ai_flights.gd):
## every placed unit's model with its LOD copies, and the AI's jets. Only those: the flight takes each one, nothing is
## left over (a wider list once held ≈ 340 MB more). Skipped: the unused player slots, the never-drawn classes. A model
## with a detailed stand-in (Models: Detailed) is listed as the stand-in, which parses with its LODs; with the switch on
## every detailed store is listed too.
static func mission_models(files: Array, bdb: Dictionary) -> Array:
	var mission_runtime := _script("res://shared/mission/mission_runtime.gd")
	var aircraft_model := _script("res://shared/aircraft/aircraft_model.gd")
	var ai_flights := _script("res://shared/ai/ai_flights.gd")
	var gltf := _script("res://shared/util/gltf.gd")
	if files.is_empty() or bdb.is_empty():
		return []
	var out := {}
	var objs: Dictionary = mission_runtime.bdb_objects(bdb)
	var present := {}
	for pr in bdb.get("present", {}).get("items", []):
		present[int(pr.get("0x1e", -1))] = pr
	var planes: Dictionary = aircraft_model.index()
	var paths: Dictionary = Settings.load_json(Settings.converted("objects/objects.json")).get(
		String(files[0].data.get("bdb", "")).to_lower(), {}
	)
	for f in files:
		for e in f.data.get("entities", {}).get("items", []):
			var obj: Dictionary = objs.get(int(e.get("0x2c6", -1)), {})
			var path: String = paths.get(str(int(obj.get("0x53c", -1))), "")
			var klass := int(obj.get("0x5aa", -1))
			var unplaced := float(e.get("0x2e4", -1)) < 0 and float(e.get("0x2ee", -1)) < 0
			if path == "" or (unplaced and String(e.get("0x2bc", "")).to_lower().begins_with("player")):
				continue
			var plane := ""
			if klass in [0x1c, 3] and int(e.get("0x320", 0)) & 1 == 0:
				plane = ai_flights._plane_of(
					planes, String(present.get(int(obj.get("0x53c", -1)), {}).get("0x64a", ""))
				)
			if plane != "":
				# A jet the AI flies: its own model (ai_flights.gd setup).
				var d: Dictionary = aircraft_model.load_descriptor(plane)
				if not d.is_empty():
					out[_jet_model(plane, d)] = true
				continue
			if klass in [0x11, 0x12, 0x1b]:
				continue
			if gltf.detailed(path) != "":
				out[gltf.detailed(path)] = true  # Gltf.object's stand-in
				continue
			out[gltf.objects_path(path)] = true
			if path.ends_with("_h.gltf"):
				out[gltf.objects_path(path.trim_suffix("_h.gltf") + "_m.gltf")] = true
				out[gltf.objects_path(path.trim_suffix("_h.gltf") + "_l.gltf")] = true
	for p in gltf.detailed_stores() if Settings.models == "detailed" else []:
		out[p] = true  # any loadout's, the AI's too (all 16 ≈ 2.4 MB of files)
	return out.keys()


## False while preload_scene()'s load or the first frame's art (prefetch_flight) is still on its threads: Fly waits
## for them over menu frames (polling) rather than in the flight scene's first frame.
static func ready_to_fly() -> bool:
	if ResourceLoader.load_threaded_get_status(SCENE) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		return false
	poll()
	return not _script("res://shared/util/img.gd").prefetching()


## Fly (both games' front ends): waits over menu frames for the flight scene's load and its first frame's art
## (ready_to_fly; one frame of ≈ 0.7 s otherwise, docs/rendering.md §1.5), then changes to the flight scene.
static func fly(tree: SceneTree) -> void:
	while not ready_to_fly():
		await tree.process_frame
	tree.change_scene_to_packed(scene())


## The full path of the model AircraftModel.create opens for `plane` (descriptor `d`): its detailed model with Models
## Detailed, else its own.
static func _jet_model(plane: String, d: Dictionary) -> String:
	var hd: String = _script("res://shared/util/gltf.gd").detailed(String(d.model))
	return hd if hd != "" else _script("res://shared/aircraft/aircraft_model.gd").plane_file(plane, d.model)


## The flight scene: preload_scene()'s (waiting for it if still loading), else loaded here.
static func scene() -> PackedScene:
	if ResourceLoader.load_threaded_get_status(SCENE) != ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
		var ps := ResourceLoader.load_threaded_get(SCENE) as PackedScene
		if ps != null:
			return ps
	return load(SCENE)


## The flight's terrain takes over the preloaded textures; the preload ends (the models parsed ahead stay for the
## flight, which takes them).
static func hand_over(to: Node3D) -> void:
	_enter_tree()
	if _alive():
		to.adopt(_terrain)
	stop(false)


## Ends the preload: its terrain node goes and, with `drop_models` (the player left the mission screens), the models
## parsed ahead too.
static func stop(drop_models := true) -> void:
	if drop_models:
		if _prefetched.x != -1:
			_script("res://shared/util/gltf.gd").drop_ahead()
		if _alive():
			_dropped.append([_terrain, _focus, _prepare_task])
			_prepare_task = -1
			_free_dropped()
	else:
		_enter_tree()
		if _alive():
			_terrain.queue_free()
			_focus.queue_free()
		_free_dropped()  # the flight has no menu frames: one dropped just before Fly would stay in memory
	_terrain = null
	_focus = null
	_target = Vector3(INF, INF, INF)
	_prefetched = Vector3i(-1, -1, -1)  # the next visit prefetches again (the flight takes each prefetch once)


## A game script by its res:// path, loaded on first use: the flight's scripts compile on the
## loader thread first (preload_scene).
static func _script(path: String) -> GDScript:
	return load(path)


static func _alive() -> bool:
	return _terrain != null and is_instance_valid(_terrain) and not _terrain.is_queued_for_deletion()
