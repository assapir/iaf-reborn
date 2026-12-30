# The whole map.ptt theatre (converted by `iaf-terrain theatre`, docs/formats/ptt.md "Converted
# layout" and "Rendering") streamed around a focus node as a quadtree of nodes: level L covers
# 1024·2^L terrain units with a 1024² colour texture at 2^L units per pixel. Near the focus the
# tree splits into finer nodes (down to the airbase insets at 1 unit per pixel), far away it stays
# coarse; every node is a grid of quads plus a skirt that hides the cracks between nodes of
# different levels. Heights are the level-6 elevation (interpolated over
# triangles like the original's inset heights, FUN_004281e0) for every node of level <= 6, a
# coarser node's own level above that. A node without its own imagery shows the part of its nearest ancestor's texture.
# Decoding (JPEG, mipmaps, BC1) runs on worker threads.
#
# Placement uses the original engine's world frame (metres; X east, Y north) with the
# georeference from meta.json, relative to `world_origin` (engine X/Y at the scene origin):
#   Godot x = X − origin.x,  Godot z = −(Y − origin.y),  Godot y = metres above sea level.
extends Node3D

## Under assets/; empty: Settings.theatre_dir() (the original's converted map.ptt, Modern IAF's own theatre in the sim).
@export var data_dir := ""
## The theatre has its own frame (meta.json "crs", Modern IAF's UTM theatre): the 1998 frame's extras stay off (the
## imagery layers, World scale Real's base move, and the install's terraintype.dat: its surface types come from
## `surface_types_file()`).
var own_frame := false
## Quads per node side of the nodes coarser than GEOM_MIN_LEVEL (finer nodes have one vertex per
## level-6 height texel, which draws the triangle-interpolated surface of height_at() exactly).
@export var far_quads := 32
## A node splits while the focus is nearer than `split_factor` × its side (at the default terrain
## detail; the Graphics page's TERRAIN DETAIL slider scales it).
@export var split_factor := 1.5
## Nothing farther than this is loaded or drawn (metres; the camera's far plane).
@export var view_range := 200000.0
## Decode workers running at once. Each takes the next wanted key itself when it finishes one, so
## loading does not wait for frames (a hidden / throttled window runs at ~1 fps). High-priority pool tasks: low-priority
## ones get 30 % of the pool's threads (threading/worker_pool/low_priority_thread_ratio, 2 of 8). More than 4 starve
## the main and render threads while the flight scene builds (docs/rendering.md §1.5).
@export var max_jobs := 4
## "Near" for `ground_ready()`: nodes within this distance (m) must be at their full detail.
@export var near_range := 8000.0
const Img := preload("res://shared/util/img.gd")
## Geometry splits down to this level everywhere; finer only where finer imagery exists.
const GEOM_MIN_LEVEL := 2
## Loaded textures unused for this long (ms) are dropped.
const EVICT_MS := 20000
## The quadtree is re-chosen when the focus has moved this far (m), after this long (ms), or when
## data arrived.
const RESELECT_M := 100.0
const RESELECT_MS := 500
const LOADED_RESELECT_MS := 100
var _loaded := false  # data arrived since the last choice

## terraintype.dat surface flags (docs/formats/ptt.md "Terrain types", FUN_004024b0).
const SURFACE_LAND := 0x1
const SURFACE_INLAND_WATER := 0x2
const SURFACE_SEA := 0x4
const SURFACE_ISLAND := 0x8
const SURFACE_RUNWAY := 0x10
## The flight model's tests (FUN_005bb9f0): water, runway, rough (off-runway land).
const SURFACE_WATER := 0x6
const SURFACE_ANY_RUNWAY := 0x30
const SURFACE_ROUGH := 0x9

var focus: Node3D
## Engine world X/Y (metres) placed at the Godot origin (keeps float precision near the player).
var world_origin := Vector2.ZERO
## The origin's moves so far (world X east, Y north; move_origin).
var moved := Vector2.ZERO
var meta := {}
var m_per_unit := 1.0
var dir := ""
var _span0 := 1024.0  # node side of level 0 in terrain units
var _theatre := PackedFloat64Array([0, 0, 0, 0])  # x0, y0, x1, y1 (terrain units)
var _height_level := 6
var _root_level := 11
var _colour_nodes := {}  # Vector3i(i, j, level) -> true (nodes with their own texture)
## Imagery layers (docs/imagery.md): nodes whose colour texture comes from a layer -> its directory
## (else the original's). Set from the Extras page choice at _ready (or `layers` before it).
var _layer_dir := {}
var layers: Array[String] = []
var _layers_set := false
const ImageryLayers := preload("res://shared/terrain/imagery_layers.gd")
## World scale Real: the new sites' nodes with the old site's fine art (IafBases.moved_insets) -> the node whose
## texture they lay it over (docs/world-scale.md §4.3).
var _inset := {}
var _inset_dir := ""
var _finest := {}  # Vector3i -> finest level with its own texture in the node's subtree
var _meshes: Array[ArrayMesh] = []
## Colour nodes load setup's pre-compressed BC1 .dds files when there (docs/rendering.md §1.5); false: always the
## JPEG, compressed at run time (tests, benches).
static var precompressed := true
var shader := load("res://shared/terrain/terrain.gdshader")

# Resources (colour texture per textured node, height texture + image per theatre node), keyed by
# Vector4i(kind, i, j, level) with kind 0 = colour, 1 = height.
var _res := {}  # key -> {"tex": Texture2D, "img": Image, "used": msec}
var _jobs: Array[int] = []  # worker task ids
var _queue: Array = []  # keys to decode, nearest first (main thread fills, workers take; under the mutex)
var _busy := {}  # keys being decoded (under the mutex)
var _results := {}  # key -> Image (from the workers; under the mutex)
var _results_mutex := Mutex.new()
var _wanted := {}  # key -> distance (this frame's requests)
var _drawn := {}  # Vector3i -> MeshInstance3D
var _blocked := 1  # splits waiting for data this frame
var _blocked_near := 1
## The resources ground_ready() waits for in this selection (the nodes within `near_range` at full
## detail, every drawn node, the heights under the focus): key -> loaded (ground_progress()).
var _near := {}
## Scene positions whose full-detail heights stay loaded besides the focus's (Modern IAF's AI jets, ai_flights.gd
## `_fly`): height_at answers there wherever the player is. Not drawn; not waited for.
var extra_heights: Array[Vector3] = []
## false: load only, draw nothing (the front end's preload, terrain_preload.gd).
var draw_nodes := true
## A tree beside the theatre in its frame (Settings.extra_theatres(): Modern IAF's Epic Fury map,
## modern-iaf/docs/terrain.md §18), a child of the theatre's node: its number (IafHeights' tree), 0 for the theatre.
## It streams around its parent's focus, only its own level-6 nodes (its roots), and keeps no scenery or surface.
var extra := 0
var _extras: Array = []
var _lod: IafLod = null  # the quadtree walk (_lod_tree)
## This node and its trees beside it, by instance id: the height nodes height_at reads are theirs (IafHeights).
var holders := PackedInt64Array()
## IAF_AI_CHECK=1 (tests): the old height_at (tests/godot/ai_oracle.gd) beside IafHeights'.
var _oracle = load("res://../tests/godot/ai_oracle.gd") if OS.get_environment("IAF_AI_CHECK") == "1" else null
var _eye := Vector3.ZERO  # focus in terrain units (x, y) and height above the ground (z, metres)
## Other views (terrain_view.gd `_update_looks`): [from (scene), direction (unit), cos of the half angle, zoom,
## height above the ground (m)] each. A node inside one's view cone counts as `zoom` times nearer, so a telephoto, the
## TV / EO picture or a camera away from the focus (an F-key view on a far unit; cos −1: all around it) sees the ground
## at the detail its pixels need: the units stand on the full-detail heights and float over coarse ground otherwise.
var looks: Array = []


## The camera away from the focus (an F-key view on a far unit: the all-around entry of `looks`), or null.
## The focus in this node's frame, the scene's (the floating origin moves the global one, terrain_view.gd _rebase).
func focus_at() -> Vector3:
	return to_local(focus.global_position)


func away_view() -> Variant:
	for l in looks:
		if float(l[2]) <= -1.0:
			return l[0]
	return null


var _last_focus := Vector3(INF, INF, INF)
var _last_select := 0

## World scale Real (docs/world-scale.md §3.3): the images are patched as they load (the old bases painted over, the
## new sites drawn and flattened) and the surface lookups go through the base moves.
var _bases_moved := false
var _bake_bounds := PackedFloat64Array()  # IafBases.bounds()
## Scenery (Graphics → MORE; terrain/scenery.gd): the buildings and trees over the Survey 2 m photo, or null.
var scenery: Node3D = null
const Scenery := preload("res://shared/terrain/scenery.gd")

## The node lists, meshes and surface tree: no engine extension and no scene tree, so the front end's preload runs it
## on a worker thread (terrain_preload.gd) before the node enters the tree (~80 ms with imagery layers); else _ready.
var _prepared := false


func prepare() -> void:
	_prepared = true
	if data_dir == "":
		data_dir = Settings.theatre_dir()
	dir = Settings.converted(data_dir)
	meta = Settings.load_json(dir.path_join("meta.json"))
	if meta.is_empty():
		return
	own_frame = meta.has("crs")
	if own_frame:
		set_layers([])
	m_per_unit = float(meta.get("units_to_metres", 1.0))
	_span0 = float(meta.node_pixels)
	_theatre = PackedFloat64Array(meta.theatre)
	_height_level = int(meta.height_level)
	_root_level = int(meta.root_level)
	for l in meta.nodes:
		for ij in meta.nodes[l]:
			_add_colour_node(Vector3i(int(ij[0]), int(ij[1]), int(l)))
	if not _layers_set:
		layers = ImageryLayers.selected()
	# Later layers do not override earlier ones (Israel's first).
	for id in layers:
		var m := ImageryLayers.manifest(id)
		var ldir := ImageryLayers.layer_dir(id)
		for l in m.get("nodes", {}):
			for ij in m.nodes[l]:
				var n := Vector3i(int(ij[0]), int(ij[1]), int(l))
				if not _layer_dir.has(n):
					_layer_dir[n] = ldir
					_add_colour_node(n)
	for l in _root_level + 1:
		_meshes.append(_grid_mesh(_span_m(l), _quads(l)))


## terraintype.dat of this theatre: own_dir()'s (the install's in the original game, Modern IAF's own in the sim); ""
## (all ground is land) for an own-frame theatre flown in the original game (the install's file is the 1998 frame's)
## or before `iaf-sim airbases` wrote the sim's.
func surface_types_file() -> String:
	if own_frame and Settings.own_dir() == Settings.install_dir():
		return ""
	var f := Settings.own_dir().path_join("terraintype.dat")
	if own_frame and not FileAccess.file_exists(f):
		push_warning("terrain: no %s yet (iaf-sim airbases): all ground is land" % f)
		return ""
	return f


func _ready() -> void:
	if not _prepared:
		prepare()
	if meta.is_empty():
		push_error("terrain: %s/meta.json not found — run tools/setup-cli.sh (iaf-terrain theatre)" % dir)
		Settings.crash("The ground's data is missing: %s/meta.json" % dir)  # Modern IAF's crash page; the original: logged
		return
	var x0 := float(meta.get("x_shift", 0))
	var y1 := float(meta.get("y_shift", 0))
	var extras: Array = [] if extra > 0 else Settings.extra_theatres()
	# With trees beside it, each tree answers the heights inside its own rect only.
	var rect := PackedFloat64Array([x0, y1 - _theatre[3] * m_per_unit, x0 + _theatre[2] * m_per_unit, y1])
	IafHeights.set_meta_at(
		extra,
		{
			"node_pixels": meta.node_pixels,
			"span": _span(_height_level),
			"sea_level_raw": meta.sea_level_raw,
			"height_scale": meta.height_scale,
			"m_per_unit": m_per_unit,
			"x_shift": x0,
			"y_shift": y1,
			"bounds": rect if extra > 0 or not extras.is_empty() else PackedFloat64Array(),
			"theatre": PackedFloat64Array([_theatre[2], _theatre[3]]),
			"extras": extras.size()
		}
	)
	holders = PackedInt64Array([get_instance_id()])
	if extra > 0:
		return
	for d in extras:
		var e = get_script().new()
		e.data_dir = d
		e.extra = _extras.size() + 1
		e.draw_nodes = draw_nodes
		e.max_jobs = max_jobs
		e.world_origin = world_origin
		e.name = "Extra%d" % e.extra
		_extras.append(e)
		add_child(e)
		holders.append(e.get_instance_id())
	_bases_moved = not own_frame and Settings.sync_bases()
	if _bases_moved:
		_add_insets()
	var types := surface_types_file()
	if not IafSurface.load(types) and types != "":
		push_error("terrain: %s not found — surface types unknown" % types)
	# A tree beside it answers outside the theatre's rect (the Epic Fury map's water; without its file all land).
	for d in extras:
		IafSurface.add(Settings.converted(d).path_join("terraintype.dat"), rect)
	_bake_bounds = IafBases.bounds() if _bases_moved else PackedFloat64Array()
	if _bases_moved:
		_fill_sources()
	if Scenery.wanted(layers):
		scenery = Scenery.new()
		scenery.name = "Scenery"
		scenery.terrain = self
		scenery.draw = draw_nodes
		add_child(scenery)


## World scale Real: the new sites' fine art (the old site's inset warped through the move), where no imagery layer
## has its own node.
func _add_insets() -> void:
	_inset_dir = dir.get_base_dir().path_join("moved_insets")
	var ns := IafBases.moved_insets(dir, _inset_dir)
	for k in range(0, ns.size(), 3):
		var n := Vector3i(ns[k + 1], ns[k + 2], ns[k])
		if not _layer_dir.has(n):
			_inset[n] = _colour_source(n)
	for n in _inset:
		_add_colour_node(n)


func _add_colour_node(n: Vector3i) -> void:
	_colour_nodes[n] = true
	var a := n
	while a.z <= _root_level and _finest.get(a, 99) > n.z:
		_finest[a] = n.z
		a = _parent(a)


## Picks the imagery layers before _ready (tests, the preload); default: the Extras page choice.
func set_layers(ids: Array[String]) -> void:
	layers = ids
	_layers_set = true


## The directory a node's colour texture is read from: its layer's, else the original's.
func colour_dir(n: Vector3i) -> String:
	return _layer_dir.get(n, dir)


## Terrain units (as in map.ptt) -> Godot position (y = 0).
func terrain_to_godot(tx: float, ty: float) -> Vector3:
	return Vector3(
		tx * m_per_unit + float(meta.get("x_shift", 0)) - world_origin.x,
		0.0,
		ty * m_per_unit - float(meta.get("y_shift", 0)) + world_origin.y
	)


## A direction / velocity: scene (X east, Y up, Z south) -> world (X east, Y north, up), and back.
static func dir_to_world(v: Vector3) -> Vector3:
	return Vector3(v.x, -v.z, v.y)


static func dir_to_scene(w: Vector3) -> Vector3:
	return Vector3(w.x, w.z, -w.y)


## Godot position -> terrain units.
func godot_to_terrain(p: Vector3) -> Vector2:
	return Vector2(
		(p.x + world_origin.x - float(meta.get("x_shift", 0))) / m_per_unit,
		(p.z - world_origin.y + float(meta.get("y_shift", 0))) / m_per_unit
	)


## Engine world coordinates (metres, X east, Y north) at the centre of the theatre.
func centre_world() -> Vector2:
	var tx := (_theatre[0] + _theatre[2]) / 2.0
	var ty := (_theatre[1] + _theatre[3]) / 2.0
	return Vector2(tx * m_per_unit + float(meta.get("x_shift", 0)), float(meta.get("y_shift", 0)) - ty * m_per_unit)


# --- quadtree ------------------------------------------------------------------------------------


func _span(level: int) -> float:
	return _span0 * float(1 << level)


func _span_m(level: int) -> float:
	return _span(level) * m_per_unit


func _quads(level: int) -> int:
	if level > GEOM_MIN_LEVEL:
		return far_quads
	return int(meta.node_pixels) >> (_height_level - level)


func _parent(n: Vector3i) -> Vector3i:
	return Vector3i(n.x >> 1, n.y >> 1, n.z + 1)


## The original's LOD distances per terrain detail 1..5 relative to detail 4 (FUN_00408ea0 tables,
## the level-3 limit 2200 / 2500 / 2900 / 3200 / 3300 m); detail = 1 + 4 × the TERRAIN DETAIL
## slider (0.25 steps, default 1.0 -> 5).
const DETAIL_SCALE := [0.69, 0.78, 0.91, 1.0, 1.03]


func _detail_factor() -> float:
	var detail := clampi(roundi(4.0 * float(Settings.terrain_detail)), 0, 4)
	return split_factor * DETAIL_SCALE[detail]


## The colour node of level `level` (or the root's, a lower one) under the scene position `p`, in this tree or one
## beside it: [the tree, the node]; empty off them all. photo_file() names its picture (the 3D cockpit's mirrors).
func photo_node(p: Vector3, level: int) -> Array:
	for t in [self] + _extras:
		if t.meta.is_empty():
			continue
		var at: Vector2 = t.godot_to_terrain(p)
		var z := mini(level, t._root_level)
		var n := Vector3i(floori(at.x / t._span(z)), floori(at.y / t._span(z)), z)
		if Rect2(0, 0, t._theatre[2], t._theatre[3]).has_point(at) and t._colour_nodes.has(n):
			return [t, n]
	return []


func photo_file(n: Vector3i) -> String:
	return _path(_key(0, n))


## The node whose texture colours `n`: itself or its nearest ancestor with imagery.
func _colour_source(n: Vector3i) -> Vector3i:
	while not _colour_nodes.has(n) and n.z < _root_level:
		n = _parent(n)
	return n


## The node whose height texture `n` samples: its level-6 ancestor, or itself above level 6.
func _height_source(n: Vector3i) -> Vector3i:
	if n.z >= _height_level:
		return n
	var k := _height_level - n.z
	return Vector3i(n.x >> k, n.y >> k, _height_level)


## The scene frame's origin moved by `s` (terrain_view.gd `_move_origin`): the world origin plus `s` (X east, Y north)
## and the drawn nodes less `s` (an extra tree moves its own).
func move_origin(s: Vector3) -> void:
	world_origin += Vector2(s.x, -s.z)
	moved += Vector2(s.x, -s.z)
	shift_scene_children(self, s)


## The scene-frame children of `n` less `s` (terrain_view.gd `_move_origin`): a plain Node3D at the origin holds its
## children in the scene frame (they move instead, and the ones added later are placed there); a node with
## `move_origin` moves its own; a top-level one keeps its global place.
static func shift_scene_children(n: Node, s: Vector3) -> void:
	for c in n.get_children():
		var k := c as Node3D
		if k == null or k.top_level or k.has_method("move_origin"):
			continue
		if k.get_class() == "Node3D" and k.transform == Transform3D.IDENTITY:
			shift_scene_children(k, s)
		else:
			k.position -= s


## The world origin of the shaders' frame (the flight's start; terrain_view.gd `origin_shift`): the shader parameters
## placed in the scene frame (the surface raster, the roads' and the bases' masks, the towns' glow) take it.
func shader_origin() -> Vector2:
	return world_origin - moved


func _key(kind: int, n: Vector3i) -> Vector4i:
	return Vector4i(kind, n.x, n.y, n.z)


func _process(_delta: float) -> void:
	if extra > 0:
		var p = get_parent()
		focus = p.focus
		world_origin = p.world_origin
		looks = p.looks
		extra_heights = p.extra_heights
	if meta.is_empty() or focus == null:
		return
	_loaded = _finish_jobs() or _loaded
	# The tree is re-chosen when data arrived (at most every LOADED_RESELECT_MS: a choice takes ~12 ms with imagery
	# layers), the focus moved or every RESELECT_MS.
	var fp := focus_at()
	var since := Time.get_ticks_msec() - _last_select
	if (_loaded and since >= LOADED_RESELECT_MS) or fp.distance_to(_last_focus) > RESELECT_M or since > RESELECT_MS:
		_reselect(fp)
	_start_jobs()


func _reselect(fp: Vector3) -> void:
	_loaded = false
	_last_focus = fp
	_last_select = Time.get_ticks_msec()
	var t := godot_to_terrain(fp)
	var g = height_at(fp)
	_eye = Vector3(t.x, t.y, maxf(0.0, fp.y - (g if g != null else 0.0)))
	var extra_at := PackedVector2Array()
	for p in extra_heights:
		extra_at.append(godot_to_terrain(p))
	var out: Dictionary = _lod_tree().select(
		{
			"eye": _eye,
			"origin": world_origin,
			"looks": looks,
			"view_range": view_range,
			"near_range": near_range,
			"detail": _detail_factor(),
			"under": t,
			"extra_heights": extra_at,
			"now": Time.get_ticks_msec()
		}
	)
	if _oracle != null:
		_oracle.check_lod(self, out)
	_wanted = out.wanted
	_near = out.near
	_blocked = out.blocked
	_blocked_near = out.blocked_near
	var selected: Dictionary = out.selected
	if draw_nodes:
		_update_drawn(selected)
	_evict()


func _update_drawn(selected: Dictionary) -> void:
	for n in _drawn.keys():
		if not selected.has(n):
			_drawn[n].queue_free()
			_drawn.erase(n)
	for n in selected:
		if not _drawn.has(n):
			_drawn[n] = _add_node(n)


func _add_node(n: Vector3i) -> MeshInstance3D:
	var cs := _colour_source(n)
	var hs := _height_source(n)
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("colour_tex", _res[_key(0, cs)].tex)
	mat.set_shader_parameter("height_tex", _res[_key(1, hs)].tex)
	var k := cs.z - n.z
	mat.set_shader_parameter("uv_origin", Vector2(n.x - (cs.x << k), n.y - (cs.y << k)) / float(1 << k))
	mat.set_shader_parameter("uv_scale", 1.0 / float(1 << k))
	# Height texels: 1024 per theatre node of level hs.z, i.e. 1024 >> (hs.z - n.z) per node.
	var hk := hs.z - n.z
	var h_span := float(meta.node_pixels) / float(1 << hk)
	mat.set_shader_parameter("h_origin", Vector2(n.x - (hs.x << hk), n.y - (hs.y << hk)) * h_span)
	mat.set_shader_parameter("h_span", h_span)
	mat.set_shader_parameter("h_texel_m", _span_m(n.z) / h_span)
	mat.set_shader_parameter("units_to_metres", m_per_unit)
	mat.set_shader_parameter("sea_level_raw", float(meta.sea_level_raw))
	mat.set_shader_parameter("height_scale", float(meta.height_scale))
	mat.set_shader_parameter("node_m", _span_m(n.z))
	# Skirt: deep enough to cover the height difference to a coarser neighbour's edge.
	mat.set_shader_parameter("skirt", 10.0 + 0.5 * _span_m(n.z) / _quads(n.z))
	mat.set_shader_parameter("quads", float(_quads(n.z)))
	# The part of the node inside the theatre (levels 7+ overhang its east / south edge).
	var s := _span(n.z)
	# The snow (far_ground.gdshaderinc): which tree's line, and its rise at the node's north and south edges.
	var map := data_dir.get_file()
	var north := float(meta.get("y_shift", 0)) - n.y * _span_m(n.z)
	var rise := Vector2(IafSky.snow_rise(map, north), IafSky.snow_rise(map, north - _span_m(n.z)))
	mat.set_shader_parameter("snow_node", Vector3(1.0 if extra > 0 else 0.0, rise.x, rise.y))
	mat.set_shader_parameter(
		"valid_uv",
		Vector2(clampf((_theatre[2] - n.x * s) / s, 0.0, 1.0), clampf((_theatre[3] - n.y * s) / s, 0.0, 1.0))
	)
	var mi := MeshInstance3D.new()
	mi.mesh = _meshes[n.z]
	mi.material_override = mat
	# Self-shadowing kilometre-sized nodes is not worth re-running the displacement per cascade.
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = terrain_to_godot((n.x + 0.5) * s, (n.y + 0.5) * s)
	add_child(mi)
	return mi


## A `span`-metre square of `quads`² quads (UV 0..1, v southwards) and a skirt around it (UV2.x =
## 1 on the skirt's lower edge, lowered in the shader); heights are applied in the shader.
static func _grid_mesh(span: float, quads: int) -> ArrayMesh:
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var uv2s := PackedVector2Array()
	var idx := PackedInt32Array()
	var row := quads + 1
	for y in row:
		for x in row:
			var uv := Vector2(x, y) / quads
			verts.append(Vector3((uv.x - 0.5) * span, 0.0, (uv.y - 0.5) * span))
			uvs.append(uv)
			uv2s.append(Vector2.ZERO)
	for y in quads:
		for x in quads:
			var a := y * row + x
			idx.append_array([a, a + 1, a + row + 1, a, a + row + 1, a + row])
	# Skirt: the border ring (clockwise) duplicated below, both windings so it shows from either side.
	var ring: Array[int] = []
	for x in quads:
		ring.append(x)
	for y in quads:
		ring.append(y * row + quads)
	for x in range(quads, 0, -1):
		ring.append(quads * row + x)
	for y in range(quads, 0, -1):
		ring.append(y * row)
	var base := verts.size()
	for v in ring:
		verts.append(verts[v])
		uvs.append(uvs[v])
		uv2s.append(Vector2(1, 0))
	for k in ring.size():
		var a: int = ring[k]
		var b: int = ring[(k + 1) % ring.size()]
		var la := base + k
		var lb := base + (k + 1) % ring.size()
		idx.append_array([a, b, lb, a, lb, la, a, lb, b, a, la, lb])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_TEX_UV2] = uv2s
	arrays[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	m.custom_aabb = AABB(Vector3(-span / 2, -2000, -span / 2), Vector3(span, 7000, span))
	return m


# --- loading -------------------------------------------------------------------------------------


## Hands this frame's wanted keys (nearest first) to the workers and starts workers up to max_jobs.
func _start_jobs() -> void:
	_results_mutex.lock()
	var keys := _wanted.keys().filter(func(k): return not _res.has(k) and not _busy.has(k) and not _results.has(k))
	keys.sort_custom(func(a, b): return _wanted[a] < _wanted[b])
	_queue = keys
	_results_mutex.unlock()
	for id in _jobs.filter(func(t): return WorkerThreadPool.is_task_completed(t)):
		WorkerThreadPool.wait_for_task_completion(id)
		_jobs.erase(id)
	while _jobs.size() < mini(max_jobs, keys.size()):
		_jobs.append(WorkerThreadPool.add_task(_work, true, "terrain decode"))


func _path(key: Vector4i) -> String:
	var base: String = _layer_dir.get(Vector3i(key.y, key.z, key.w), dir) if key.x == 0 else dir
	return base.path_join(
		"L%d/%s_%d_%d.%s" % [key.w, "c" if key.x == 0 else "h", key.y, key.z, "jpg" if key.x == 0 else "png"]
	)


## Worker: decodes queued keys until the queue is empty.
func _work() -> void:
	while true:
		_results_mutex.lock()
		if _queue.is_empty():
			_results_mutex.unlock()
			return
		var key: Vector4i = _queue.pop_front()
		_busy[key] = true
		_results_mutex.unlock()
		var img := _decode(key)
		_results_mutex.lock()
		_results[key] = img
		_busy.erase(key)
		_results_mutex.unlock()


## Colour -> mipmapped BC1 (setup's pre-compressed .dds beside the tile when there, else the JPEG compressed here);
## heights -> RG8 (R = high byte, G = low byte of the raw u16).
func _decode(key: Vector4i) -> Image:
	var n := Vector3i(key.y, key.z, key.w)
	if key.x == 0 and not _inset.has(n) and not _needs_bake(key):
		return load_colour(_path(key))
	var img := _inset_image(n) if key.x == 0 and _inset.has(n) else Image.load_from_file(_path(key))
	if img != null and _needs_bake(key):
		img.set_meta("bake", true)  # patched on the main thread (_finish_jobs), then compressed there
		return img
	if img != null:
		if key.x == 0:
			img.generate_mipmaps()
			Img.compress_s3tc(img)
		else:
			img.convert(Image.FORMAT_RG8)
	return img


## A colour node's JPEG `jpg` as a mipmapped BC1 image: setup's pre-compressed .dds beside it when there (and
## `precompressed`), else the JPEG compressed here; null when it cannot be read. Thread-safe (the decode workers, the
## briefing map's loader).
static func load_colour(jpg: String) -> Image:
	if precompressed:
		var dds := jpg.get_basename() + ".dds"
		if FileAccess.file_exists(dds):
			var d := Image.new()
			if d.load_dds_from_buffer(FileAccess.get_file_as_bytes(dds)) == OK:
				return d
	var img := Image.load_from_file(jpg)
	if img != null:
		img.generate_mipmaps()
		Img.compress_s3tc(img)
	return img


## A new site's node: its colour source's part with the old site's warped fine art laid over it (alpha blended).
func _inset_image(n: Vector3i) -> Image:
	var b: Vector3i = _inset[n]
	var img := Image.load_from_file(_path(_key(0, b)))
	var over := Image.load_from_file(_inset_dir.path_join("L%d/c_%d_%d.png" % [n.z, n.x, n.y]))
	if img == null or over == null:
		return img
	var k := b.z - n.z
	var w := img.get_width() >> k
	img = img.get_region(Rect2i((n.x - (b.x << k)) * w, (n.y - (b.y << k)) * w, w, w))
	img.convert(Image.FORMAT_RGBA8)
	img.resize(over.get_width(), over.get_height(), Image.INTERPOLATE_BILINEAR)
	over.convert(Image.FORMAT_RGBA8)
	img.blend_rect(over, Rect2i(Vector2i.ZERO, over.get_size()), Vector2i.ZERO)
	img.convert(Image.FORMAT_RGB8)
	return img


## World scale Real: the old sites' fill colour from level FILL_LEVEL (≈ 10 m a pixel), so every node and level
## paints the old paved surface alike (docs/world-scale.md §4.3). Nodes missing there leave each node its own.
const FILL_LEVEL := 3


func _fill_sources() -> void:
	var ks := IafBases.fill_nodes(FILL_LEVEL)
	var imgs: Array[Image] = []
	var keys: Array[Vector4i] = []
	for k in range(0, ks.size(), 2):
		var key := Vector4i(0, ks[k], ks[k + 1], FILL_LEVEL)
		if not _colour_nodes.has(Vector3i(key.y, key.z, key.w)) or keys.has(key):
			continue
		var img := Image.load_from_file(_path(key))
		if img != null:
			img.convert(Image.FORMAT_RGB8)
			imgs.append(img)
			keys.append(key)
	for n in imgs.size():
		IafBases.fill_source(
			imgs[n].get_data(),
			imgs[n].get_width(),
			imgs[n].get_height(),
			FILL_LEVEL,
			keys[n].y,
			keys[n].z,
			n == imgs.size() - 1
		)


## World scale Real: true when the node lies on a base's old or new site (IafBases.bounds()).
func _needs_bake(key: Vector4i) -> bool:
	if _bake_bounds.is_empty():
		return false
	var s := _span_m(key.w)
	var x0 := key.y * s + float(meta.get("x_shift", 0))
	var y1 := float(meta.get("y_shift", 0)) - key.z * s
	for b in range(0, _bake_bounds.size(), 4):
		if (
			_bake_bounds[b] <= x0 + s
			and _bake_bounds[b + 2] >= x0
			and _bake_bounds[b + 1] <= y1
			and _bake_bounds[b + 3] >= y1 - s
		):
			return true
	return false


## A node's image with the base moves' patches (IafBases: colour RGB8 then mipmapped and compressed, heights RG8).
## ponytail: on the main thread (the extension is not callable from the decode workers): ~10–40 ms per patched node,
## only the few nodes on the ten bases' sites; a Rust worker if it shows as a hitch.
static func _bake(img: Image, key: Vector4i) -> Image:
	var w := img.get_width()
	var h := img.get_height()
	if key.x == 0:
		img.convert(Image.FORMAT_RGB8)
		img = Image.create_from_data(
			w, h, false, Image.FORMAT_RGB8, IafBases.bake_colour(img.get_data(), w, h, key.w, key.y, key.z)
		)
		img.generate_mipmaps()
		Img.compress_s3tc(img)
		return img
	img.convert(Image.FORMAT_RG8)
	return Image.create_from_data(
		w, h, false, Image.FORMAT_RG8, IafBases.bake_heights(img.get_data(), w, h, key.w, key.y, key.z)
	)


## Takes the decoded images (texture upload on the main thread) for up to UPLOAD_MS a frame, the rest the next
## frames; true if any. `block`: stops the queue, waits for the running decodes and takes them all.
const UPLOAD_MS := 4


func _finish_jobs(block := false) -> bool:
	if block:
		_stop_jobs()
	var t0 := Time.get_ticks_msec()
	var any := false
	while true:
		_results_mutex.lock()
		if _results.is_empty() or (not block and Time.get_ticks_msec() - t0 >= UPLOAD_MS):
			_results_mutex.unlock()
			return any
		var key: Vector4i = _results.keys()[0]
		var img: Image = _results[key]
		_results.erase(key)
		_results_mutex.unlock()
		if img == null:
			push_error("terrain: cannot load %s" % _path(key))
			img = Image.create(1, 1, false, Image.FORMAT_RG8 if key.x == 1 else Image.FORMAT_RGB8)
		elif img.has_meta("bake"):
			img = _bake(img, key)
		elif img.has_meta("s3tc"):  # a release bundle: compressed here, on the main thread (Img.compress_s3tc)
			Img.compress_s3tc(img)
		if not _res.has(key):
			_feed_heights(key, img)
		_res[key] = {
			"tex": ImageTexture.create_from_image(img),
			"img": img if key.x == 1 else null,
			"used": Time.get_ticks_msec()
		}
		if _lod != null:
			_lod.loaded(key, _res[key].used)
		any = true
	return any


func _evict() -> void:
	for key in _lod_tree().evict(Time.get_ticks_msec(), draw_nodes):
		_drop_heights(key)
		_res.erase(key)


## The quadtree walk in Rust (IafLod), made at the first choice with the tree's colour nodes and the textures loaded.
func _lod_tree() -> IafLod:
	if _lod == null:
		var colour := PackedInt32Array()
		for n in _colour_nodes:
			colour.append_array([n.x, n.y, n.z])
		_lod = IafLod.create(
			{
				"span0": _span0,
				"theatre": PackedFloat64Array([_theatre[2], _theatre[3]]),
				"root_level": _root_level,
				"height_level": _height_level,
				"extra": extra > 0,
				"m_per_unit": m_per_unit,
				"x_shift": float(meta.get("x_shift", 0)),
				"y_shift": float(meta.get("y_shift", 0))
			},
			colour
		)
		for key in _res:
			_lod.loaded(key, int(_res[key].used))
	return _lod


## True while any node in range is still waiting for its data (full detail everywhere).
func missing_after_frame() -> bool:
	_results_mutex.lock()
	var pending := not (_queue.is_empty() and _busy.is_empty() and _results.is_empty())
	_results_mutex.unlock()
	return _blocked > 0 or pending or _extras.any(func(e): return e.missing_after_frame())


## Stops the loading without a wait: no new decodes; true once none runs, when the node goes without holding the frame
## (a preload dropped, terrain_preload.gd).
func let_go() -> bool:
	process_mode = Node.PROCESS_MODE_DISABLED
	_results_mutex.lock()
	_queue.clear()
	_results_mutex.unlock()
	var parts := _extras + ([scenery] if scenery != null else [])
	return (
		parts.map(func(p): return p.let_go()).all(func(b): return b) and _jobs.all(WorkerThreadPool.is_task_completed)
	)


## Empties the queue and waits for the running decodes (their images stay in _results).
func _stop_jobs() -> void:
	_results_mutex.lock()
	_queue.clear()
	_results_mutex.unlock()
	for id in _jobs:
		WorkerThreadPool.wait_for_task_completion(id)
	_jobs.clear()


## How much of the ground_ready() work is done (0..1): the loaded share of the resources it waits
## for (the loading screen keeps its maximum).
func ground_progress() -> float:
	if ground_ready():
		return 1.0
	if _near.is_empty():
		return 0.0
	var n := 0
	for k in _near:
		if _near[k]:
			n += 1
	var cells: Vector2i = scenery.near_done() if scenery != null and focus != null else Vector2i.ZERO
	return float(n + cells.y) / float(_near.size() + cells.x)


## Takes over the textures another terrain node has loaded (the front end's preload of the start
## area, terrain_preload.gd): its running decodes finish first. The next frame re-chooses the tree.
func adopt(other: Node) -> void:
	other._finish_jobs(true)
	if other.layers != layers or other._bases_moved != _bases_moved:
		return  # loaded with other imagery or world scale (the Extras choice changed since)
	var now := Time.get_ticks_msec()
	for k in other._res:
		if not _res.has(k):
			_feed_heights(k, other._res[k].img)
			_res[k] = other._res[k]
			_res[k].used = now
			if _lod != null:
				_lod.loaded(k, now)
	if scenery != null and other.scenery != null:
		scenery.adopt(other.scenery)
	for i in mini(_extras.size(), other._extras.size()):
		_extras[i].adopt(other._extras[i])
	_last_select = 0
	_last_focus = Vector3(INF, INF, INF)


## True once the ground around the focus is at full detail (nodes within `near_range`), its
## heights are loaded and the near scenery is drawn: the flight can start.
func ground_ready() -> bool:
	return (
		not meta.is_empty()
		and focus != null
		and _blocked_near == 0
		and _extras.all(func(e): return e._blocked_near == 0)
		and height_at(focus_at()) != null
		and (scenery == null or scenery.ground_ready())
	)


# --- heights and surface types -------------------------------------------------------------------


## Terrain height in metres at a Godot position (null while its heights aren't loaded): the
## level-6 elevation interpolated over triangles split along the north-west -> south-east diagonal
## (the original's inset heights, FUN_004281e0) — the surface the nodes of level <= 2 draw (one
## vertex per texel or finer). The sea is at its data height, as drawn.
func height_at(pos: Vector3) -> Variant:
	if meta.is_empty():
		return null
	var h: Variant = IafHeights.at_scene(pos, world_origin, holders, extra)
	if _oracle != null:
		_oracle.check_height(self, pos, h)
	return h


## Height inside a texel from its corners (a north-west, b north-east, c south-west, d south-east)
## at (fx, fy): the triangle a-b-d when fx >= fy, else a-c-d (terrain.gdshader does the same).
static func _triangle(a: float, b: float, c: float, d: float, fx: float, fy: float) -> float:
	if fx >= fy:
		return a + (b - a) * fx + (d - b) * fy
	return a + (d - c) * fx + (c - a) * fy


static func _raw(img: Image, x: int, y: int) -> float:
	var c := img.get_pixel(x, y)
	return float(roundi(c.r * 255.0) * 256 + roundi(c.g * 255.0))


## Surface flags at a Godot position (terraintype.dat through FUN_004024b0, read by IafSurface; through the base
## moves in World scale Real): SURFACE_* bits; 0 when the file is missing.
func surface_at(pos: Vector3) -> int:
	return IafBases.surface(world_origin.x + pos.x, world_origin.y - pos.z)


## Let running decode jobs finish before the node (and its mutex) goes away.
func _exit_tree() -> void:
	_stop_jobs()


## The node's heights leave the Rust height field with the node itself (height_at answers out of the tree too, as
## from its own images).
func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for key in _res:
			_drop_heights(key)


## The full-detail height nodes go to the Rust height field too (IafHeights: the weapons' and sensors' line of sight
## and impacts read it without a call into height_at per sample).
func _feed_heights(key: Vector4i, img: Image) -> void:
	if key.x == 1 and key.w == _height_level and img != null:
		IafHeights.add_held(extra, key.y, key.z, img.get_width(), img.get_data(), get_instance_id())


func _drop_heights(key: Vector4i) -> void:
	if key.x == 1 and key.w == _height_level:
		IafHeights.remove_held(extra, key.y, key.z, get_instance_id())
