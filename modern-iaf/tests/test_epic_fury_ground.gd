# The Epic Fury map's water and main roads in flight (modern-iaf/docs/terrain.md §18.2, §18.6), headless: mission
# ramon_four_ship with the map beside the theatre.
#   - The surface types: the Caspian, Lake Urmia and the Mediterranean off Syria are water (the map's own, outside the
#     theatre's rect); Tehran land; the sea off Tel Aviv still water (the theatre's).
#   - The roads: after GroundRoads.open() (Roads Detailed off) a main road near Tehran, and a route on the main roads
#     from Tehran to Qom.
#   IAF_DEFAULT_SETTINGS=1 godot --headless --audio-driver Dummy --path modern-iaf \
#     -s ../modern-iaf/tests/test_epic_fury_ground.gd --log-file <temp>
extends "res://../tests/godot/base.gd"

## UTM 36N (gdaltransform EPSG:4326 -> EPSG:32636).
const CASPIAN := Vector2(2052868, 4297315)  # 50.5° E, 37.5° N, off Rasht
const URMIA := Vector2(1601175, 4235093)  # 45.45° E, 37.6° N
const SYRIA_SEA := Vector2(736703, 3898320)  # 35.6° E, 35.2° N, off Baniyas
const TEL_AVIV_SEA := Vector2(650973, 3552640)  # 34.6° E, 32.1° N
const TEHRAN := Vector2(2172838, 4109405)  # 51.39° E, 35.69° N
const QOM := Vector2(2147970, 3982164)  # 50.88° E, 34.64° N


func run() -> void:
	var s := settings()
	if s.extra_theatres().is_empty() or not s.has_converted("terrain/iran/terraintype.dat"):
		print("NEEDS DATA: the Epic Fury map with its surface types (iaf-sim terrain-iran)")
		return
	var id := sim_mission("ramon_four_ship")
	if id < 0:
		print("NEEDS DATA: this test reads the sim's compiled missions (./modern-iaf-setup)")
		return
	s.ground_roads = "original"
	load("res://flight/fly.gd").start(id)
	var tv: Node = null
	while tv == null or tv.get("flight") == null or tv.waiting_for_ground:
		await process_frame
		tv = current_scene
	await frames(2)
	var water := func(p: Vector2) -> bool:
		return (tv.terrain.surface_at(tv.world_to_scene(Vector3(p.x, p.y, 0))) & tv.terrain.SURFACE_WATER) != 0
	check(water.call(CASPIAN), "the Caspian is water")
	check(water.call(URMIA), "Lake Urmia is water")
	check(water.call(SYRIA_SEA), "the sea off Syria is water")
	check(water.call(TEL_AVIV_SEA), "the sea off Tel Aviv is water (the theatre's)")
	check(not water.call(TEHRAN), "Tehran is land")
	# Loaded here: a script preloaded by the test compiles before the autoloads (Settings) exist.
	var ground_roads: GDScript = load("res://shared/terrain/ground_roads.gd")
	var t0 := Time.get_ticks_usec()
	check(ground_roads.open(), "the road layer opens")
	print("GroundRoads.open with the map's layers: %.0f ms" % ((Time.get_ticks_usec() - t0) / 1000.0))
	var n: Dictionary = IafRoads.nearest(TEHRAN, 3)
	check(not n.is_empty() and float(n.distance) < 2000.0, "a main road near Tehran (%s)" % n.get("distance"))
	var r: PackedVector2Array = IafRoads.route(TEHRAN, QOM, 3)
	check(
		r.size() >= 2 and r[r.size() - 1].distance_to(QOM) < 5000.0, "a route on the main roads to Qom (%d)" % r.size()
	)
