# Scenery (docs/scenery.md §3): the switch only with the scenery files and a Survey 2 m Israel imagery (Settings
# read_config, Graphics → MORE), and the cells loaded and freed around the terrain's focus. The cells are our own test
# files (a 20 m house and a tree in the 3 × 3 cells around one of the layer's level-1 nodes), read by IafScenery. The
# rest of the theatre's cells (a stub theatre.json): the Israel region's always, the outside ones over Sentinel-2.
extends "res://../tests/godot/base.gd"

const TMP := "user://test_scenery"
var _terrain: GDScript


func run() -> void:
	var Scenery: GDScript = load("res://shared/terrain/scenery.gd")
	_terrain = load("res://shared/terrain/terrain.gd")
	var layer := load("res://shared/terrain/imagery_layers.gd").manifest("mapi2015") as Dictionary
	if layer.is_empty():
		print("SKIP test_scenery: no mapi2015 imagery converted")
		return
	Scenery.base_dir = ProjectSettings.globalize_path(TMP)
	var meta: Dictionary = settings().load_json(
		settings().assets_dir().path_join("converted/terrain/theatre/meta.json")
	)
	# A cell with all eight neighbours in the layer, its manifest (stub) listing them.
	var have := {}
	for ij in layer.nodes["1"]:
		have[Vector2i(int(ij[0]), int(ij[1]))] = true
	var c := Vector2i(-1, -1)
	for k in have:
		var all := true
		for d in [Vector2i(-1, -1), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1)]:
			all = all and have.has(k + d)
		if all:
			c = k
			break
	_write_manifest([])

	# --- the gate: no files -> greyed and off ---
	check(not Scenery.available(), "no manifest: not available")
	_read({"imagery_israel": "mapi2015", "scenery": "on"})
	check(settings().scenery == "off", "read_config: no files -> off")
	var it: Array = await _row("scenery")
	check(
		(
			it.size() == 3
			and not it[1].available
			and it[1].label == "On"
			and not it[2].available
			and it[2].label == "Not downloaded"
		),
		"no files: On and Detailed greyed, Detailed says Not downloaded"
	)

	var cells := []
	for j in range(c.y - 4, c.y + 5):
		for i in range(c.x - 4, c.x + 5):
			cells.append("%d_%d" % [i, j])
			if absi(i - c.x) <= 1 and absi(j - c.y) <= 1:
				_write_cell(meta, Vector2i(i, j))
	_write_manifest(cells)
	check(Scenery.available(), "manifest: available")
	_read({"imagery_israel": "original", "scenery": "on"})
	check(settings().scenery == "off", "read_config: Original imagery -> off")
	_read({"imagery_israel": "mapi2015_modern", "scenery": "on"})
	check(settings().scenery == "on", "read_config: Survey 2 m modern -> stays on")
	_read({"imagery_israel": "mapi2015", "scenery": "detailed"})
	check(settings().scenery == "detailed", "read_config: Detailed stays Detailed")
	_read({"imagery_israel": "original", "scenery": "detailed"})
	check(settings().scenery == "off", "read_config: Detailed over Original imagery -> off")
	_read({"imagery_israel": "mapi2015", "scenery": "bogus"})
	check(settings().scenery == "off", "read_config: an unknown value -> off")
	_fe.pref_work["imagery_israel"] = "original"
	it = await _row("scenery")
	check(
		not it[1].available and it[1].label == "On" and not it[2].available and it[2].label == "Needs Survey 2 m",
		"Original imagery (unsaved): On and Detailed greyed, Detailed says Needs Survey 2 m"
	)
	_fe.pref_work["imagery_israel"] = "mapi2015"
	it = await _row("scenery")
	check(it[1].available and it[1].label == "On", "Survey 2 m picked (unsaved): On available")
	_click(it[1])
	check(_fe.pref_work.scenery == "on", "a click turns Scenery on")
	check(it[2].available and it[2].label == "Detailed", "Detailed available")
	_click(it[2])
	check(_fe.pref_work.scenery == "detailed", "a click picks Detailed")
	var im: Array = await _row("imagery_israel")
	_click(im[0])
	check(
		_fe.pref_work.imagery_israel == "original" and _fe.pref_work.scenery == "off", "Original imagery: Scenery off"
	)
	_fe.queue_free()

	# --- the cells around the focus, On and Detailed ---
	for mode in ["on", "detailed"]:
		await _stream(Scenery, meta, c, mode)

	await _hand_over(meta, c)

	# --- the rest of the theatre (docs/scenery.md §1.7): its Israel-region cells always, its outside ones over
	# Sentinel-2 only, their roofs in Sentinel-2's look ---
	var inside := Vector2i(200, 250)
	var outside := Vector2i(150, 100)
	var f := FileAccess.open(TMP.path_join("converted/scenery/theatre.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify({"israel": [[inside.x, inside.y]], "outside": [[outside.x, outside.y]]}))
	f.close()
	for ids: Array[String] in [["mapi2015"] as Array[String], ["mapi2015", "sentinel2_modern"] as Array[String]]:
		var t: Node3D = _terrain.new()
		t.set_layers(ids)
		var focus := Node3D.new()
		root.add_child(focus)
		t.focus = focus
		root.add_child(t)
		var s2 := ids.size() == 2
		check(
			t.scenery._cells.has(c) and t.scenery._cells.has(inside), "%s: the Survey's and the region's cells" % [ids]
		)
		check(t.scenery._cells.has(outside) == s2, "%s: the outside cells only over Sentinel-2" % [ids])
		check(t.scenery.modern_outside == s2 and not t.scenery.modern, "%s: the outside roofs' look" % [ids])
		t.queue_free()
		focus.queue_free()
		await frames(2)
	Scenery.base_dir = ""
	settings().scenery = "off"
	settings().shadow_reach = "original"
	settings().imagery_israel = "original"


## The cells around a focus over cell `c` streamed with Scenery = `mode`, then freed 30 km away.
func _stream(sc: GDScript, meta: Dictionary, c: Vector2i, mode: String) -> void:
	settings().scenery = mode
	# Shadow reach (docs/rendering.md §3.1): Far with Detailed, so both ways are checked.
	settings().shadow_reach = "far" if mode == "detailed" else "original"
	var t: Node3D = _terrain.new()
	var ids: Array[String] = ["mapi2015"]
	t.set_layers(ids)
	var focus := Node3D.new()
	root.add_child(focus)
	t.focus = focus
	root.add_child(t)
	check(t.scenery != null, "terrain made its scenery")
	var span: float = t._span(1)
	focus.position = t.terrain_to_godot((c.x + 0.5) * span, (c.y + 0.5) * span) + Vector3(0, 500, 0)
	var t0 := Time.get_ticks_msec()
	while not (t.ground_ready() and t.scenery.drawn().has(c)) and Time.get_ticks_msec() - t0 < 60000:
		await process_frame
	check(t.scenery.drawn().has(c), "%s: the focus' cell is drawn" % mode)
	check(t.ground_ready(), "ground_ready with the near scenery")
	var reach: float = sc.RANGE + sc.AHEAD
	var far: Array = t.scenery.loaded().filter(func(k): return t.scenery._dist(k, focus.position) > reach)
	check(far.is_empty(), "nothing loaded beyond %d m (%s)" % [reach, far])
	var node: Node3D = t.scenery._cells[c].node
	check(node.get_child_count() >= 2, "near + far meshes and trees (%d nodes)" % node.get_child_count())
	var mat: ShaderMaterial = t.scenery._cells[c].mats[0]
	var shader: Shader = load(sc.DETAILED_SHADER if mode == "detailed" else sc.SHADER)
	check(mat.shader == shader, "%s: its building shader" % mode)
	# Building colours (docs/scenery.md §3.4): Photo by default.
	check(mat.get_shader_parameter("palette_colours") == settings().building_palette, "%s: building colours" % mode)
	var far_reach: bool = settings().shadow_reach == "far"
	# The drawn meshes cast none; Shadow reach Far: a shadow-only copy of each near one, with no material (scenery.gd
	# _upload: Godot's depth-only path).
	var meshes := node.get_children().filter(func(n): return n is MeshInstance3D)
	var drawn := meshes.filter(func(n): return n.material_override != null)
	var copies := meshes.filter(func(n): return n.material_override == null)
	var near_n := drawn.filter(func(n): return not n.material_override.get_shader_parameter("far_model")).size()
	check(
		drawn.all(func(n): return n.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF),
		"%s: the drawn meshes cast no shadow themselves" % mode
	)
	check(
		(
			copies.size() == (near_n if far_reach else 0)
			and copies.all(func(n): return n.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY)
		),
		"%s: a shadow copy per near mesh with Shadow reach Far (%d copies, %d near)" % [mode, copies.size(), near_n]
	)
	var roofs := node.get_children().filter(
		func(n): return n is MultiMeshInstance3D and n.multimesh.mesh in sc._roof_meshes
	)
	check(roofs.is_empty() == (mode == "on"), "%s: roof clutter %d tiles" % [mode, roofs.size()])
	# A light in the group (a flash): its cell's buildings lit per pixel while it shows (scenery.gd _light_cells; On's
	# shader alone is lit per vertex).
	# The scene moved by a floating-origin step (terrain_view.gd render_shift), the focus with it: the light is placed
	# by its global position, the cells are in the terrain's frame.
	var shift := Vector3(8192, 0, 0)
	t.position -= shift
	focus.position -= shift
	var lamp := OmniLight3D.new()
	lamp.omni_range = 600.0
	lamp.add_to_group(sc.LIT_GROUP)
	root.add_child(lamp)
	lamp.global_position = t.to_global(t.focus_at())
	await frames(2)
	check(not mat.shader.code.contains("vertex_lighting"), "%s: lit per pixel by a light in the cell" % mode)
	lamp.global_position += Vector3(5000, 0, 0)  # beyond its reach (and the cell's)
	await frames(2)
	check(mat.shader == shader, "%s: its own shader again once the light is out of reach" % mode)
	lamp.free()
	t.position += shift
	focus.position += shift
	var house := _house(meta, c)
	check(IafScenery.top(house) > 10.0, "IafScenery has the house (top %.1f m)" % IafScenery.top(house))
	var n0: int = t.scenery.loaded().size()
	# 30 km east: the old cells are freed.
	focus.position += Vector3(30000, 0, 0)
	await frames(10)
	check(not t.scenery.loaded().has(c) and not is_instance_valid(node), "moved 30 km: the old cell freed")
	check(IafScenery.top(house) == 0.0, "drop_cell: IafScenery forgot it")
	print("cells loaded at the start: %d" % n0)
	t.queue_free()
	focus.queue_free()
	await frames(2)


## The front end's preload handed to the flight (TerrainPreload.hand_over) more than RESELECT_MS after the preload last
## chose its cells: IafScenery keeps the cells the flight took. A cell file that cannot be read, or whose buildings
## cannot be made, does not hold the flight's start.
func _hand_over(meta: Dictionary, c: Vector2i) -> void:
	settings().scenery = "on"
	var tp: GDScript = load("res://shared/terrain/terrain_preload.gd")
	var bad := c + Vector2i(1, 0)
	var f := FileAccess.open(TMP.path_join("converted/scenery/L1/s_%d_%d.bin" % [bad.x, bad.y]), FileAccess.WRITE)
	f.store_string("not a cell")
	f.close()
	var ids: Array[String] = ["mapi2015"]
	var made := []
	for i in 2:  # the preload's terrain, the flight's
		var focus := Node3D.new()
		root.add_child(focus)
		var t: Node3D = _terrain.new()
		t.draw_nodes = i == 1
		t.process_mode = Node.PROCESS_MODE_INHERIT if i == 0 else Node.PROCESS_MODE_DISABLED
		t.set_layers(ids)
		t.focus = focus
		made.append([t, focus])
	var pre: Node3D = made[0][0]
	root.add_child(pre)
	var span: float = pre._span(1)
	for m in made:
		m[1].position = pre.terrain_to_godot((c.x + 0.9) * span, (c.y + 0.5) * span) + Vector3(0, 500, 0)
	var t0 := Time.get_ticks_msec()
	while not (pre.ground_ready() and pre.scenery._cells[c].state == "prepared") and Time.get_ticks_msec() - t0 < 60000:
		await process_frame
	check(pre.ground_ready(), "the preload's near ground, a cell file unreadable")
	check(pre.scenery._cells[bad].state == "none", "the unreadable cell is given up")
	# Another drawing terrain over the same cells (the TSD's target window) opened and closed: the preload has them
	# again afterwards.
	var win_focus := Node3D.new()
	root.add_child(win_focus)
	win_focus.position = made[0][1].position
	var win: Node3D = _terrain.new()
	win.set_layers(ids)
	win.focus = win_focus
	root.add_child(win)
	t0 = Time.get_ticks_msec()
	while not win.ground_ready() and Time.get_ticks_msec() - t0 < 30000:
		await process_frame
	check(win.ground_ready(), "a second terrain over the same cells is ready")
	win.queue_free()
	win_focus.queue_free()
	await create_timer(2.5).timeout
	check(IafScenery.top(_house(meta, c)) > 10.0, "the second one gone: the preload has the cells")
	tp._terrain = pre
	tp._focus = made[0][1]
	var t: Node3D = made[1][0]
	root.add_child(t)
	# A long frame, as the flight's build makes them: a node after the terrains in the tree takes 200 ms.
	var slow := Node.new()
	var code := GDScript.new()
	code.source_code = "extends Node\n\n\nfunc _process(_delta: float) -> void:\n\tOS.delay_msec(200)\n"
	code.reload()
	slow.set_script(code)
	root.add_child(slow)
	await process_frame
	pre.scenery._last_select = -1000000
	tp.hand_over(t)
	t.process_mode = Node.PROCESS_MODE_INHERIT
	await frames(2)
	slow.queue_free()
	var house := _house(meta, c)
	check(
		IafScenery.top(house) > 10.0, "hand-over: IafScenery keeps the flight's cells (%.1f m)" % IafScenery.top(house)
	)
	t0 = Time.get_ticks_msec()
	while not t.ground_ready() and Time.get_ticks_msec() - t0 < 30000:
		await process_frame
	check(t.ground_ready(), "hand-over: the flight's ground is ready")
	check(
		t.scenery._cells[c].has("node") and t.scenery._cells[c].node.get_child_count() >= 2,
		"hand-over: the focus' cell has its buildings"
	)
	# A cell whose mesh never comes.
	var sc: GDScript = t.scenery.get_script()
	t.scenery._cells[bad] = {"state": "preparing"}
	sc._owner[bad] = t.scenery.get_instance_id()
	check(not t.ground_ready(), "a cell's mesh under way holds the start")
	sc.give_up_ms = 500
	t0 = Time.get_ticks_msec()
	while not t.ground_ready() and Time.get_ticks_msec() - t0 < 10000:
		await process_frame
	check(t.ground_ready() and t.scenery._cells[bad].state == "none", "given up after give_up_ms: the flight goes on")
	sc.give_up_ms = 20000
	t.queue_free()
	made[1][1].queue_free()
	await frames(2)
	_write_cell(meta, bad)


## The north-west corner of cell `k` (world X east, Y north; IafScenery.cell_origin).
func _corner(meta: Dictionary, k: Vector2i) -> Vector2:
	var s := 2048.0 * float(meta.units_to_metres)
	return Vector2(k.x * s + float(meta.x_shift), float(meta.y_shift) - k.y * s)


## The house's centre, world frame, at 1000 m (top() reads the height above the ground there).
func _house(meta: Dictionary, k: Vector2i) -> Vector3:
	var o := _corner(meta, k)
	return Vector3(o.x + 110.0, o.y - 110.0, 1000.0)


## A cell file (crates/iaf-avionics/src/scenery.rs): one 20 m square house, 12 m high, plaster, and one pine.
func _write_cell(meta: Dictionary, k: Vector2i) -> void:
	var o := _corner(meta, k)
	DirAccess.make_dir_recursive_absolute(TMP.path_join("converted/scenery/L1"))
	var f := FileAccess.open(TMP.path_join("converted/scenery/L1/s_%d_%d.bin" % [k.x, k.y]), FileAccess.WRITE)
	f.store_buffer("IAFS".to_ascii_buffer())
	for v in [1, 1, 1]:  # version, buildings, trees
		f.store_32(v)
	f.store_16(4)
	f.store_buffer(PackedByteArray([0, 0]))  # flat roof, plaster
	f.store_float(12.0)
	f.store_buffer(PackedByteArray([180, 90, 70, 170, 100, 80, 0, 4]))  # roof 1998, modern, OSM, 4 levels
	for p in [Vector2(100, -120), Vector2(120, -120), Vector2(120, -100), Vector2(100, -100)]:
		f.store_float(o.x + p.x)
		f.store_float(o.y + p.y)
	for v in [o.x + 200.0, o.y - 200.0, 9.0]:
		f.store_float(v)
	f.store_buffer(PackedByteArray([0, 0, 0, 0]))
	f.close()


func _write_manifest(cells: Array) -> void:
	DirAccess.make_dir_recursive_absolute(TMP.path_join("converted/scenery"))
	var p := TMP.path_join("converted/scenery/manifest.json")
	if cells.is_empty():
		DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
		return
	var f := FileAccess.open(p, FileAccess.WRITE)
	f.store_string(JSON.stringify({"attribution": "test", "cells": cells}))
	f.close()


func _read(prefs: Dictionary) -> void:
	var cfg := ConfigFile.new()
	for k in prefs:
		cfg.set_value("gameplay", k, prefs[k])
	settings().read_config(cfg)


var _fe: Node


## The items of row `key` on Graphics → MORE (the front end made once; as test_ground_textures.gd).
func _row(key: String) -> Array:
	if _fe == null:
		_fe = load("res://menu/front_end.tscn").instantiate()
		root.add_child(_fe)
		await frames(3)
		_fe.screen = "pref"
		_fe._enter_screen()
		await frames(3)
	settings().pref_page = _fe.GFX_MORE
	await frames(2)
	var keys: Array = _fe._extras_rows().map(func(r): return r[0])
	_fe._extras_scroll(mini(keys.find(key), _fe._extras_max_top()))
	await frames(2)
	return _fe._extras_items().filter(func(i): return i.key == key)


func _click(item: Dictionary) -> void:
	var q: Vector2 = _fe._to_screen(_fe.CONTENT.position + item.rect.get_center())
	_fe._gui_input(mouse_button(q, true))
	_fe._gui_input(mouse_button(q, false))
