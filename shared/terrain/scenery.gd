# Scenery (ours, Graphics → MORE, Settings.scenery; docs/scenery.md §3): the buildings and trees setup generates over
# the Survey of Israel 2 m photo, streamed around the terrain's focus. One cell per level-1 node of the mapi2015 layer
# (assets/converted/scenery/L1/s_<i>_<j>.bin, the layer's own keys), and the rest of the theatre's cells
# (theatre.json, docs/scenery.md §1.7: the Israel region's over the 1998 art; outside it over the Sentinel-2 layer,
# only while that is shown); the cells within RANGE of the focus are loaded on
# worker threads (IafScenery parses the file), their meshes made on IafScenery's own threads (on the heights
# IafHeights has) and uploaded a chunk per frame, drawn as a near mesh (walls with windows, roofs; to NEAR m), a far
# mesh (bare prisms; NEAR to RANGE m), one MultiMesh per tree kind (to TREES m) and per roof item (to ROOF_ITEMS m).
# Owned by terrain.gd (its focus, its world origin, its layers). Rendering only: the queries (roof heights, the EO
# ray) are IafScenery's.
extends Node3D

const ShaderWarmup := preload("res://shared/util/shader_warmup.gd")

## Buildings are drawn to RANGE (m). Cells are loaded within RANGE + AHEAD of the focus (horizontal, to the cell's
## square), so a cell is made and uploaded before it comes into view (1.5 km: 6 s at 250 m/s), and freed beyond
## RANGE + KEEP.
const RANGE := 4500.0
const AHEAD := 1500.0
const KEEP := 2500.0
const NEAR := 2500.0
const TREES := 2000.0
## Far towns Light (Settings.scenery_far, the sim's default): the trees end here (m) instead of TREES, inside the
## scenery's GPU budget on the Iris Xe (modern-iaf/docs/scenery.md §6: 7 %); the photo under them shows their crowns.
const TREES_LIGHT := 1200.0
## Trees draw their full model to this distance (m), the far one beyond; they grow in over the last TREES_GROW m
## before TREES. Buildings: the near model to NEAR, the far one to RANGE, rising from the ground over the last GROW m.
## Each tree and building by its own distance (scenery_tree.gdshader, scenery.gdshader); a 500 m tile's trees are
## drawn while any of them may be (TILE_REACH: half a tile's diagonal), a 250 m tile's buildings likewise (_upload).
const TREES_NEAR := 700.0
const TREES_GROW := 300.0
const TILE_REACH := 360.0
const GROW := 400.0
## The roof clutter (heaters, tanks, stair heads) is drawn to ROOF_ITEMS m, shrinking onto the roof over the last
## ROOF_GROW m (scenery_roof.gdshader, each item by its own distance).
const ROOF_ITEMS := 700.0
const ROOF_GROW := 150.0
## The near model's flat roofs drop their parapet's inner faces where the 0.8 m parapet is under PARAPET_PX pixels
## tall (scenery.gdshader parapet_m, from the camera's field of view and the window's height, in 50 m steps): about
## 0.1 ms over Tel Aviv (modern-iaf/docs/scenery.md §6).
const PARAPET := 0.8
const PARAPET_PX := 1.5
## The cells re-chosen when the focus moved this far (m) or after this long (ms).
const RESELECT_M := 200.0
const RESELECT_MS := 1000
## Workers at once (the terrain's decodes have priority: 4 of them).
const MAX_JOBS := 2
## Building vertices uploaded per frame (IafScenery makes their arrays on its threads; the main thread copies and
## uploads them): a frame's pieces stop once they reach it (a mesh chunk is at most 60,000) or at a cell's trees.
const UPLOAD_VERTICES := 60000
## Damage states read back this often (ms).
const DAMAGE_MS := 1000
## Wall materials (iaf_tools::thirdparty::SCENERY_WALLS, in the cell file's wall index order: plaster, stone, concrete,
## corrugated steel), listed by setup in this file.
const WALL_LIST := "scenery.json"
const WALL_COUNT := 4
## Tree kinds (the cell file's TreeKind): trunk height, canopy [shape, bottom, top, radius] in metres for a 10 m tree,
## canopy colour (linear). Shapes: cone; dome (_dome: a mature Aleppo pine's crown is round and blunt, a cone read as
## a fir plantation); ball; fan (palm fronds).
const KINDS := [
	[3.0, ["dome", 2.5, 10.0, 2.6], Color(0.05, 0.10, 0.04)],  # pine: a rounded crown, a blunt top
	[3.0, ["ball", 2.5, 9.0, 3.6], Color(0.12, 0.15, 0.07)],  # broadleaf (olive, carob, oak)
	[8.5, ["fan", 8.8, 10.0, 3.8], Color(0.12, 0.17, 0.06)],  # palm: fronds arching from the trunk top
	[1.5, ["cone", 1.0, 10.0, 1.1], Color(0.04, 0.08, 0.03)],  # cypress
]
const TRUNK := Color(0.16, 0.11, 0.07)
const ImageryLayers := preload("res://shared/terrain/imagery_layers.gd")
const GroundTextures := preload("res://shared/terrain/ground_textures.gd")
const SHADER := "res://shared/terrain/scenery.gdshader"
const DETAILED_SHADER := "res://shared/terrain/scenery_detailed.gdshader"
const TREE_SHADER := "res://shared/terrain/scenery_tree.gdshader"
const ROOF_SHADER := "res://shared/terrain/scenery_roof.gdshader"
## The point and spot lights that light buildings (a bomb's flash, a motor's glow, the landing light, the aprons'
## floodlights) are in this group: the cells within a shown one's reach draw their buildings lit per pixel
## (building_shader(true)), so the light makes its pool on a wall; the rest stay lit per vertex, inside the GPU budget
## (modern-iaf/docs/scenery.md §6).
const LIT_GROUP := "scenery_lit"
## A light's per-pixel reach (m) at most: farther, a flash's light is under a twentieth of its light 15 m away (1 / d),
## and a flash's 600 m would put 1.9 ms of buildings per pixel over Tel Aviv at night (0.7 ms more, 8 %).
const LIT_REACH := 300.0
const FOLIAGE_SHADER := "res://shared/terrain/scenery_foliage.gdshader"
const FOLIAGE_FAR_SHADER := "res://shared/terrain/scenery_foliage_far.gdshader"
## The foliage textures setup composes (iaf_tools::foliage, under GroundTextures.dir()), the texture array's layers.
const FOLIAGE_LAYERS := ["broadleaf", "conifer", "palm", "bark"]
## Per tree kind with the foliage textures: its layer, leaf colour and trunk colour (linear albedo), crown sway (m).
const FOLIAGE := [
	[1, Color(0.057, 0.09, 0.028), Color(0.12, 0.09, 0.07)],  # pine (Aleppo pine: mid green, a little olive)
	[0, Color(0.1, 0.12, 0.055), Color(0.11, 0.1, 0.09)],  # broadleaf (olive, carob, oak: grey-green)
	[2, Color(0.1, 0.13, 0.045), Color(0.15, 0.13, 0.1)],  # palm
	[1, Color(0.045, 0.07, 0.03), Color(0.11, 0.085, 0.065)],  # cypress (dark green)
]
## With the foliage textures: the full model to foliage_near m (its leaf cards cost more to fill than the plain
## canopy), cross-faded to the light one over TREES_BAND m each side. A picture through a long lens (the shot scripts)
## sets it farther before its flight starts, then reset_trees(): the light model's six sides show there.
static var foliage_near := 250.0
const TREES_BAND := 50.0

## The folder holding converted/<Settings.scenery_dir()> ("" = Settings.assets_dir(); tests point it elsewhere).
static var base_dir := ""
## Detailed night lights at night: the windows lit (terrain_view.gd _night_detailed).
static var night := false
static var _walls: Texture2DArray
## The SCENERY_ORTHO, IRAN_COLOURS and per-pixel copies of the buildings' shaders (building_shader()), by base
## shader and kind.
static var _variants := {}
static var _walls_read := false
static var _tree_meshes: Array = []
static var _roof_meshes: Array = []
static var _foliage: Texture2DArray
static var _foliage_read := false
static var _trees_m := 0.0
static var _parapet_m := NEAR

var terrain: Node3D
## The Survey 2 m layer shown in Israel (mapi2015 = 1998 colours, mapi2015_modern = the photo's): the roofs' colours.
var modern := false
## The same outside Israel (sentinel2_modern): the roofs' colours of the theatre's cells in `_outside`.
var modern_outside := false
var _outside := {}  # Vector2i -> true: the theatre's cells outside the Israel region (their own roof colours)
## false: load only (the front end's preload terrain); the flight's terrain adopts the loaded cells.
var draw := true
var _span := 0.0  # a cell's side (m)
## Vector2i -> {state: "wait" (not loaded) | "loaded" (in IafScenery, origin) | "preparing" (IafScenery making its
## meshes) | "prepared" (made, waiting in IafScenery) | "uploading" (node, mat; pieces arriving) | "built" (drawn) |
## "none" (no file)}.
var _cells := {}
var _live: Array = []  # the cells within RANGE + KEEP of the focus at the last reselect (the per-frame work's list)
var _view := Vector3.ZERO  # the camera away from the focus (terrain.away_view), else the focus
var _last_view := Vector3(INF, INF, INF)
var _queue: Array = []  # cells to load, nearest first (under the mutex)
var _busy := {}  # cells a worker has (under the mutex)
var _results := {}  # Vector2i -> worker result (under the mutex)
var _mutex := Mutex.new()
var _jobs: Array[int] = []
var _last_focus := Vector3(INF, INF, INF)
var _last_select := 0
var _last_damage := 0
var _night_shown := false
var _materials: Array[ShaderMaterial] = []
var _lit_cells := 0  # the cells lit per pixel (_light_cells)
## The longest a flight's start waits for the near cells (ms): they take a few seconds at most; under the 30 s after
## which Modern IAF's loading counts as stuck (modern-iaf/flight/loading_screen.gd STUCK_MS).
static var give_up_ms := 20000
var _late_since := 0  # when the count of missing near cells last changed (ground_ready)
var _late_cells := 0  # how many were missing at the last look
var _gave_up := false  # reported
## IafScenery is one store for the process, by cell: Vector2i -> the instance id of the scenery node whose cell it is.
## Only that node unloads it. A drawing node (the flight's, the TSD's target window) takes a cell over; the front end's
## preload leaves another's alone. A node that lost a cell loads it again (_build_some).
static var _owner := {}
## The cells of the scenery beside the theatre's (Settings.extra_scenery_dirs(): Modern IAF's Epic Fury map), Vector2i
## -> their folder; the theatre's own cells are in dir(). Read by the workers, written only in _ready.
var _cell_dirs := {}


static func dir() -> String:
	if base_dir != "":
		return base_dir.path_join("converted").path_join(Settings.scenery_dir())
	return Settings.converted(Settings.scenery_dir())


static func manifest() -> Dictionary:
	return Settings.load_json(dir().path_join("manifest.json"))


## Setup made the scenery and the game can read it.
static func available() -> bool:
	if base_dir == "" and not Settings.has_converted(Settings.scenery_dir().path_join("manifest.json")):
		return false  # a probe, not a read (Modern IAF's gate)
	return not manifest().is_empty()


## The Survey 2 m layers (the only imagery scenery is shown over).
static func survey(id: String) -> bool:
	return id in ["mapi2015", "mapi2015_modern"]


## The render guard: Scenery on, the files there and a Survey 2 m layer among the terrain's `layers` (Modern IAF: any
## ground, Settings.scenery_everywhere).
static func wanted(layers: Array) -> bool:
	return (
		Settings.scenery != "off"
		and available()
		and (Settings.scenery_everywhere() or layers.any(func(l): return survey(String(l))))
	)


## Scenery = Detailed: the facades, the streets' occlusion and the roof clutter (docs/scenery.md §3.3).
static func detailed() -> bool:
	return Settings.scenery == "detailed"


## The cells (Vector2i -> true): the level-1 nodes of the Survey layer `id` (scenery stands only over its photo; none
## for "").
## Setup writes a file only for the nodes with a building or tree; the others read as "none" once.
static func cells_for(id: String) -> Dictionary:
	var out := {}
	if id == "":
		return out  # no Survey layer shown (Modern IAF: its cells are the theatre's)
	for ij in ImageryLayers.manifest(id).get("nodes", {}).get("1", []):
		out[Vector2i(int(ij[0]), int(ij[1]))] = true
	return out


## The rest of the theatre's cells (Vector2i -> true) of `region` in theatre.json: "israel" (over the 1998 art) or
## "outside" (over the Sentinel-2 layer).
static func theatre_cells(region: String) -> Dictionary:
	var out := {}
	for ij in Settings.load_json(dir().path_join("theatre.json")).get(region, []):
		out[Vector2i(int(ij[0]), int(ij[1]))] = true
	return out


## The Sentinel-2 layers (the theatre's cells outside the Israel region stand over them only).
static func sentinel(id: String) -> bool:
	return id in ["sentinel2", "sentinel2_modern"]


## The wall textures (the SCENERY list's colour over its mean, every mip level), read once; null when setup has
## not fetched them (the walls are then plain).
static func walls() -> Texture2DArray:
	if _walls_read:
		return _walls
	_walls_read = true
	var imgs: Array[Image] = []
	var mats: Array = Settings.load_json(GroundTextures.dir().path_join(WALL_LIST)).get("materials", [])
	if mats.size() != WALL_COUNT:
		return null
	for m in mats:
		var img := GroundTextures.mips(
			GroundTextures.dir().path_join(String(m.id)).path_join("albedo.bc1"), Image.FORMAT_DXT1, 8
		)
		if img == null:
			return null
		imgs.append(img)
	var t := Texture2DArray.new()
	if t.create_from_images(imgs) == OK:
		_walls = t
	return _walls


# --- scenery targets (docs/scenery.md §5) ---------------------------------------------------------------------------

## The original models a scenery target's marker draws when its building is not in the flight: an office block, or a
## factory from STAND_IN_AREA m² of footprint (inferred).
const STAND_INS := ["stationary/ofice/ofice1_h.gltf", "stationary/fctry/fctry1_h.gltf"]
const STAND_IN_AREA := 1500.0
const STAND_IN_NAMES := [["office block", "בניין משרדים"], ["factory", "מפעל"]]
const REASONS := {
	"off": ["Scenery is off", "התפאורה כבויה"],
	"release": ["the mission was made with another scenery", "המשימה נבנתה עם תפאורה אחרת"],
	"missing": ["the building is not in this scenery", "הבניין אינו בתפאורה הזו"],
}


## Why a scenery target's building (entity field `scenery` = "<i>_<j>:<index>") is not in this flight: "off" (Scenery
## off or not over the Survey 2 m layer), "release" (the mission's `scenery_release` is another setup's), "missing"
## (no such building); "" when it stands.
static func target_reason(e: Dictionary, release: String) -> String:
	if not wanted([Settings.imagery_israel]):
		return "off"
	if String(manifest().get("release", "")) != release:
		return "release"
	var id := String(e.get("scenery", "")).split(":")
	if id.size() != 2:
		return "missing"
	# The cell file's header: "IAFS", version, building count (crates/iaf-avionics/src/scenery.rs).
	var f := FileAccess.open(dir().path_join("L1/s_%s.bin" % id[0]), FileAccess.READ)
	if f == null or f.get_length() < 16:
		return "missing"
	f.seek(8)
	return "" if int(id[1]) < f.get_32() else "missing"


## The original model a scenery target stands in with (by its footprint, `scenery_area`).
static func stand_in(e: Dictionary) -> int:
	return 1 if float(e.get("scenery_area", 0.0)) >= STAND_IN_AREA else 0


## The briefing's lines on the mission's scenery targets (`lang` "en" / "he"): the building, the buildings around
## it, and the original model it is drawn as when its building is not in the flight.
static func target_lines(main: Dictionary, lang: String) -> Array:
	var he := 1 if lang == "he" else 0
	var out := []
	for e in main.get("entities", {}).get("items", []):
		if not (e is Dictionary and e.has("scenery") and int(e.get("0x14", 0)) == 0):
			continue
		var h := roundi(float(e.get("scenery_height", 0.0)))
		var n := int(e.get("scenery_count", 0))
		var line := (
			(
				"%s: בניין בגובה %d מ'; %d בניינים בטווח ק\"מ."
				if he
				else "%s: a building %d m high; %d building%s within 1 km."
			)
			% ([String(e.get("0x2bc", "")), h, n] + ([] if he else ["" if n == 1 else "s"]))
		)
		var why := target_reason(e, String(main.get("scenery_release", "")))
		if why != "":
			line += (
				(" מוצג כ%s מקורי (%s)." if he else " Shown as an original %s (%s).")
				% [STAND_IN_NAMES[stand_in(e)][he], REASONS[why][he]]
			)
		out.append(line)
	return out


## Draws the building and tree materials once behind the loading screen (their shaders compile there, not at the
## first town), as Gltf.ModelDetail.warm_up; null when Scenery is off.
static func warm_up(camera: Camera3D, layers: Array) -> Node3D:
	if not wanted(layers):
		return null
	var n := Node3D.new()
	n.name = "SceneryWarmUp"
	var quad := QuadMesh.new()
	quad.size = Vector2(0.001, 0.001)
	var mats: Array[Material] = [building_material(PackedByteArray())]
	var lit := building_material(PackedByteArray())
	lit.shader = building_shader(true)
	mats.append(lit)
	if not Settings.extra_scenery_dirs().is_empty():
		mats.append(building_material(PackedByteArray(), true))  # the Epic Fury map's
		var lit_iran := building_material(PackedByteArray(), true)
		lit_iran.shader = building_shader(true, true)
		mats.append(lit_iran)
	for kind in KINDS.size():
		var tm: ArrayMesh = tree_mesh(kind)
		for s in tm.get_surface_count():
			mats.append(tm.surface_get_material(s))
	if detailed():
		mats.append(roof_mesh(0).surface_get_material(0))
	for k in mats.size():
		var mi := MeshInstance3D.new()
		mi.mesh = quad
		mi.material_override = mats[k]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = Vector3(0.0001 * k, 0.0, -0.5)
		n.add_child(mi)
	camera.add_child(n)
	return n


## The buildings' shader: Settings.scenery_ortho() compiles it with SCENERY_ORTHO; `pixel` lit per pixel (near a
## LIT_GROUP light); `iran` with IRAN_COLOURS (the Epic Fury map's cells: the region's roof and wall colours,
## scenery_palette.gdshaderinc). Each copy made once.
static func building_shader(pixel := false, iran := false) -> Shader:
	var base: Shader = load(DETAILED_SHADER if detailed() else SHADER)
	var ortho: bool = Settings.scenery_ortho()
	pixel = pixel and base.code.contains(", vertex_lighting;")
	if not ortho and not pixel and not iran:
		return base
	var key := [base, ortho, pixel, iran]
	if not _variants.has(key):
		var code := base.code
		if ortho:
			code = code.replace("shader_type spatial;", "shader_type spatial;\n#define SCENERY_ORTHO")
		if iran:
			code = code.replace("shader_type spatial;", "shader_type spatial;\n#define IRAN_COLOURS")
		if pixel:
			code = code.replace(", vertex_lighting;", ";")
		_variants[key] = ShaderWarmup.shader(code)
	return _variants[key]


## The buildings' material with their damage states (_set_damage); a base's buildings take it too (base_furniture.gd).
static func building_material(damage: PackedByteArray, iran := false) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = building_shader(false, iran)
	var w := walls()
	m.set_shader_parameter("walls", w)
	m.set_shader_parameter("has_walls", w != null)
	m.set_shader_parameter("night", night)
	m.set_shader_parameter("palette_colours", Settings.building_palette)
	m.set_shader_parameter("near_m", NEAR)
	m.set_shader_parameter("far_m", RANGE)
	m.set_shader_parameter("grow_m", GROW)
	_set_damage(m, damage)
	return m


## The cell's damage states (a byte per building, 0 = intact) as a 256-wide R8 texture.
static func _set_damage(m: ShaderMaterial, damage: PackedByteArray) -> void:
	var rows := maxi(1, ceili(damage.size() / 256.0))
	var data := damage.duplicate()
	data.resize(256 * rows)
	var img := Image.create_from_data(256, rows, false, Image.FORMAT_R8, data)
	m.set_shader_parameter("damage", ImageTexture.create_from_image(img))
	m.set_meta("damage", damage)


## A 10 m tree of `kind` (KINDS), our own mesh, scaled per tree: with the foliage textures (foliage()) leaf cards
## round a solid core on a barked trunk (_foliage_tree); without them a six-sided trunk and a low-poly canopy in one
## colour. A tree kind's model: the full one, or `far` the light one for TREES_NEAR..trees_m().
static func tree_mesh(kind: int, far := false) -> ArrayMesh:
	if not _tree_meshes.is_empty() and _trees_m != trees_m():
		reset_trees()  # Far towns changed since they were made: their materials' reach
	_trees_m = trees_m()
	if _tree_meshes.is_empty():
		var tex := foliage()
		for f in [false, true]:
			for k in KINDS.size():
				if tex != null and f:
					_tree_meshes.append(_make_far_tree(k, _far_foliage_material(k)))
				elif tex != null:
					_tree_meshes.append(_foliage_tree(k, tex))
				elif f:
					_tree_meshes.append(_make_far_tree(k, _tree_material(KINDS[k][2], true)))
				else:
					_tree_meshes.append(_make_tree(k))
	return _tree_meshes[clampi(kind, 0, KINDS.size() - 1) + (KINDS.size() if far else 0)]


## The foliage textures (FOLIAGE_LAYERS, every mip level), read once; null when setup has not made them (the trees
## are then plain).
static func foliage() -> Texture2DArray:
	if _foliage_read:
		return _foliage
	_foliage_read = true
	var imgs: Array[Image] = []
	for l in FOLIAGE_LAYERS:
		var path := GroundTextures.dir().path_join("trees/%s.bc3" % l)
		var img := GroundTextures.mips(path, Image.FORMAT_DXT5, 16) if FileAccess.file_exists(path) else null
		if img == null:
			return null
		imgs.append(img)
	var t := Texture2DArray.new()
	if t.create_from_images(imgs) == OK:
		_foliage = t
	return _foliage


## The trees' reach (m): TREES, or TREES_LIGHT with Far towns Light.
static func trees_m() -> float:
	return TREES_LIGHT if Settings.scenery_far == "light" else TREES


## Forgets the read textures and the made models (tests switch the folders).
static func reset_trees() -> void:
	_tree_meshes = []
	_foliage = null
	_foliage_read = false


## A textured tree of `kind` in one surface (scenery_foliage.gdshader: its vertex colour holds the occlusion, the sway,
## the solid core and the trunk): 16–30 leaf cards round a core, the trunk. The far model is the plain canopy
## (_make_far_tree, _far_foliage_material). A seeded generator: the same model every time.
static func _foliage_tree(kind: int, tex: Texture2DArray) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 11 + kind
	var spec: Array = KINDS[kind]
	var c: Array = spec[1]
	match kind:
		0:
			_conifer(st, rng, c[1], c[2], c[3], 6, 5, -0.35, 2.5)
		1:
			_broadleaf(st, rng, c[1], c[2], c[3], 16)
		2:
			_palm(st, rng, c[1], c[3], 10)
		3:
			_conifer(st, rng, c[1], c[2], c[3], 7, 3, 2.2, 1.0)
	_trunk(st, 0.12 if kind == 2 else 0.18, 0.22 if kind == 2 else 0.3, spec[0] + 0.5, 6)
	var mesh := st.commit()
	var m := ShaderMaterial.new()
	m.shader = load(FOLIAGE_SHADER)
	m.set_shader_parameter("foliage", tex)
	m.set_shader_parameter("layer", float(FOLIAGE[kind][0]))
	m.set_shader_parameter("albedo", _linear(FOLIAGE[kind][1]))
	m.set_shader_parameter("trunk", _linear(FOLIAGE[kind][2]))
	m.set_shader_parameter("near_m", foliage_near)
	m.set_shader_parameter("band_m", TREES_BAND)
	mesh.surface_set_material(0, m)
	return mesh


## The far model's material with the foliage textures (scenery_foliage_far.gdshader): the plain canopy shapes, solid
## (cut-out cards cost too much to fill over a forest), in the near model's colour, each tree its own shade.
static func _far_foliage_material(kind: int) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(FOLIAGE_FAR_SHADER)
	m.set_shader_parameter("albedo", _linear(FOLIAGE[kind][1]))
	m.set_shader_parameter("near_m", foliage_near)
	m.set_shader_parameter("band_m", TREES_BAND)
	m.set_shader_parameter("far_m", trees_m())
	m.set_shader_parameter("grow_m", TREES_GROW)
	return m


## One vertex: colour r = occlusion, g = sway, b = solid core, a = trunk (scenery_foliage.gdshader).
static func _vert(st: SurfaceTool, p: Vector3, n: Vector3, uv: Vector2, col: Color) -> void:
	st.set_normal(n)
	st.set_uv(uv)
	st.set_color(col)
	st.add_vertex(p)


## A leaf card: the texture's square centred at `at`, spanning `right` and `up` (the texture's u and −v); its corners
## take the crown's round normal about `centre` (radii `r`), dark toward the heart and the underside.
static func _card(st: SurfaceTool, at: Vector3, right: Vector3, up: Vector3, centre: Vector3, r: Vector3) -> void:
	var corners := [[-1, 1, Vector2(0, 0)], [1, 1, Vector2(1, 0)], [1, -1, Vector2(1, 1)], [-1, -1, Vector2(0, 1)]]
	var v := []
	for k in corners:
		var p: Vector3 = at + right * 0.5 * k[0] + up * 0.5 * k[1]
		var q := (p - centre) / r
		var n := q.normalized() if q.length() > 0.01 else Vector3.UP
		var ao := lerpf(0.4, 1.0, smoothstep(-1.0, 1.0, n.y)) * lerpf(0.65, 1.0, clampf(q.length(), 0.0, 1.0))
		v.append([p, n, k[2], Color(ao, clampf(q.length(), 0.0, 1.0), 0.0, 0.0)])
	for i in [0, 1, 2, 0, 2, 3]:
		_vert(st, v[i][0], v[i][1], v[i][2], v[i][3])


## A solid core: an ellipsoid (`c`, radii `r`) of `seg` × 3 faces, the clump texture tiled on it, dark (inside).
static func _core(st: SurfaceTool, c: Vector3, r: Vector3, seg: int, cone := false) -> void:
	var rings := 1 if cone else 3
	var pts := []
	for i in rings + 1:
		var lat := PI * i / rings
		var row := []
		for j in seg + 1:
			var lon := TAU * j / seg
			var y := cos(lat) if not cone else 1.0 - 2.0 * i
			var rad := sin(lat) if not cone else float(i)
			var d := Vector3(rad * cos(lon), y, rad * sin(lon))
			row.append([c + d * r, d.normalized(), Vector2(2.0 * j / seg, 1.5 * i / rings)])
		pts.append(row)
	for i in rings:
		for j in seg:
			var quad := [pts[i][j], pts[i][j + 1], pts[i + 1][j + 1], pts[i + 1][j]]
			for k in [0, 1, 2, 0, 2, 3]:
				var e: Array = quad[k]
				var ao := lerpf(0.3, 0.55, smoothstep(-1.0, 1.0, e[1].y))
				_vert(st, e[0], e[1], e[2], Color(ao, 0.3, 1.0, 0.0))


## A round crown (broadleaf): `n` cards spread over an ellipsoid from `bottom` to `top`, radius `r`, each facing out.
static func _broadleaf(
	st: SurfaceTool, rng: RandomNumberGenerator, bottom: float, top: float, r: float, n: int
) -> void:
	var c := Vector3(0, (bottom + top) / 2.0, 0)
	var radii := Vector3(r, (top - bottom) / 2.0, r)
	_core(st, c, radii * 0.78, 6)
	var size := 3.8
	for i in n:
		# A Fibonacci spiral over the sphere, nudged.
		var y := 1.0 - 2.0 * (i + 0.5) / n
		var a := i * 2.39996 + rng.randf_range(-0.3, 0.3)
		var d := Vector3(sqrt(1.0 - y * y) * cos(a), y, sqrt(1.0 - y * y) * sin(a)).normalized()
		# Out to the old canopy's size: the cards' leaves reach its surface (a smaller crown left gaps where a tree
		# had stood).
		var at := c + d * radii * rng.randf_range(0.68, 0.82)
		var t := d.cross(Vector3.UP if absf(d.y) < 0.9 else Vector3.RIGHT).normalized()
		t = t.rotated(d, rng.randf_range(0.0, TAU))
		var s := size * rng.randf_range(0.85, 1.15)
		_card(st, at, t * s, d.cross(t) * s, c, radii)


## A cone crown (pine, cypress): `tiers` rings of `per` cards from `bottom` to `top`, radius `r` at the bottom; each
## card reaches out from the axis, `rise` its slope (negative: drooping like a pine's branches, large: upright as a
## cypress's).
static func _conifer(
	st: SurfaceTool,
	rng: RandomNumberGenerator,
	bottom: float,
	top: float,
	r: float,
	tiers: int,
	per: int,
	rise: float,
	taper: float
) -> void:
	var h := top - bottom
	var c := Vector3(0, bottom + h * 0.4, 0)
	var radii := Vector3(r, h * 0.6, r)
	_core(st, Vector3(0, bottom + h * 0.45, 0), Vector3(r * 0.6, h * 0.55, r * 0.6), 6, true)
	for i in tiers:
		var y := bottom + h * (i + 0.5) / tiers * 0.92
		# The tiers' reach by height: 1 - f^taper (1 a cone; more, a rounder crown wide up to near its top).
		var rad := r * (1.0 - pow((y - bottom) / h, taper)) + 0.25
		for j in per:
			var a := TAU * (j + rng.randf_range(-0.2, 0.2)) / per + i * 0.9
			var out := Vector3(cos(a), rise, sin(a)).normalized()
			var t := Vector3(-sin(a), 0, cos(a))
			var s := (rad * 1.5 + 0.6) * rng.randf_range(0.85, 1.15)
			var at := Vector3(cos(a) * rad * 0.45, y, sin(a) * rad * 0.45) + out * s * 0.3
			_card(st, at, t * s, out * s, c, radii)
	# The leader at the top: two crossed upright cards (a cone's only; a round crown has none).
	var tip := Vector3(0, top - 0.9, 0)
	for k in 2 if taper <= 1.0 else 0:
		var t := Vector3(cos(k * PI / 2.0), 0, sin(k * PI / 2.0))
		_card(st, tip, t * 1.4, Vector3.UP * 1.8, c, radii)


## A palm's crown at `top` (the trunk's top): `n` fronds, each a strip arching out to `reach` and drooping, the frond
## texture along it (its base at v = 1); the young ones upright, the old ones hanging.
static func _palm(st: SurfaceTool, rng: RandomNumberGenerator, top: float, reach: float, n: int) -> void:
	var segs := 3
	for i in n:
		var a := TAU * (i + rng.randf_range(-0.25, 0.25)) / n
		var d := Vector3(cos(a), 0, sin(a))
		var side := Vector3(-d.z, 0, d.x)
		var lift := rng.randf_range(-0.6, 1.0)  # >0 upright, <0 hanging
		var length := reach * rng.randf_range(0.95, 1.25)
		var rows := []
		for k in segs + 1:
			var t := float(k) / segs
			# Out along d, up then down: a parabola, its peak by the lift.
			var y := length * (0.55 + 0.35 * lift) * t - length * (0.75 - 0.2 * lift) * t * t
			var p := Vector3(0, top, 0) + d * length * t * (0.95 - 0.15 * maxf(lift, 0.0)) + Vector3(0, y, 0)
			var w := 2.5 * sin(PI * (0.08 + 0.84 * t)) if k > 0 else 0.3
			var ao := lerpf(0.55, 1.0, (lift + 0.6) / 1.6)
			var nrm := (Vector3.UP + d * 0.4).normalized()
			# A shallow V across: the leaflets fold up from the rib.
			var v := 0.97 - 0.94 * t
			(
				rows
				. append(
					[
						[p - side * w * 0.5 + Vector3(0, 0.12 * w, 0), nrm, Vector2(0, v), Color(ao, t, 0, 0)],
						[p, nrm, Vector2(0.5, v), Color(ao * 0.9, t, 0, 0)],
						[p + side * w * 0.5 + Vector3(0, 0.12 * w, 0), nrm, Vector2(1, v), Color(ao, t, 0, 0)],
					]
				)
			)
		for k in segs:
			for half in 2:
				var q := [rows[k][half], rows[k][half + 1], rows[k + 1][half + 1], rows[k + 1][half]]
				for m in [0, 1, 2, 0, 2, 3]:
					_vert(st, q[m][0], q[m][1], q[m][2], q[m][3])


## The trunk: `seg` sides, radius `r_top` / `r_foot`, `h` m high, the bark tiled about every 1.5 m.
static func _trunk(st: SurfaceTool, r_top: float, r_foot: float, h: float, seg: int) -> void:
	for j in seg:
		var q := []
		for e in [[j, 0.0], [j + 1, 0.0], [j + 1, h], [j, h]]:
			var a: float = TAU * e[0] / seg
			var rad := lerpf(r_foot, r_top, e[1] / h)
			var d := Vector3(cos(a), 0, sin(a))
			var ao := lerpf(0.55, 0.85, e[1] / h)
			q.append([d * rad + Vector3(0, e[1], 0), d, Vector2(float(e[0]) / seg, e[1] / 1.5), Color(ao, 0, 0, 1)])
		for m in [0, 2, 1, 0, 3, 2]:
			_vert(st, q[m][0], q[m][1], q[m][2], q[m][3])


## A tree surface's material: its colour, the model it belongs to (scenery_tree.gdshader picks per tree by distance).
static func _tree_material(colour: Color, far: bool) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(TREE_SHADER)
	m.set_shader_parameter("albedo", _linear(colour))
	m.set_shader_parameter("far_model", far)
	m.set_shader_parameter("near_m", TREES_NEAR)
	m.set_shader_parameter("far_m", trees_m())
	m.set_shader_parameter("grow_m", TREES_GROW)
	return m


## A linear colour as a shader's vec3. A Color passed to a vec3 uniform reached the shader converted from sRGB to
## linear (measured on the foliage shaders, which have no source_color hint): every tree was about ten times too
## dark (docs/scenery.md §3.2).
static func _linear(c: Color) -> Vector3:
	return Vector3(c.r, c.g, c.b)


## A rounded crown in 3 `n` triangles, centred like the CylinderMesh it stands in for: a ring of `radius` at the
## foot, one of 0.6 `radius` at 70 % of the height `h`, the apex; an ellipsoid's normals (straight up at the top), so
## it is lit as a round, blunt crown, not a cone.
static func _dome(n: int, radius: float, h: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var top := Vector3(0, h / 2.0, 0)
	var y0 := -h / 2.0
	var y1 := -h / 2.0 + 0.7 * h
	for i in n:
		var a0 := TAU * i / n
		var a1 := TAU * (i + 1) / n
		var d0 := Vector3(cos(a0), 0, sin(a0))
		var d1 := Vector3(cos(a1), 0, sin(a1))
		var b0 := d0 * radius + Vector3(0, y0, 0)
		var b1 := d1 * radius + Vector3(0, y0, 0)
		var u0 := d0 * radius * 0.6 + Vector3(0, y1, 0)
		var u1 := d1 * radius * 0.6 + Vector3(0, y1, 0)
		var nb0 := (d0 + Vector3(0, 0.3, 0)).normalized()
		var nb1 := (d1 + Vector3(0, 0.3, 0)).normalized()
		var nu0 := (d0 + Vector3(0, 1.5, 0)).normalized()
		var nu1 := (d1 + Vector3(0, 1.5, 0)).normalized()
		for v in [
			[b0, nb0], [u1, nu1], [b1, nb1], [b0, nb0], [u0, nu0], [u1, nu1], [u0, nu0], [top, Vector3.UP], [u1, nu1]
		]:
			st.set_normal(v[1])
			st.add_vertex(v[0])
	return st.commit()


## A palm's crown: `n` fronds from the trunk top (y 0), each rising to `h` at 40 % of its length and drooping to the
## tip at `radius`, 1.5 h below the top; both faces drawn (each triangle twice, wound both ways).
static func _fronds(n: int, radius: float, h: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var w := 0.3
	for i in n:
		var a := TAU * (i + 0.5 * (i % 2)) / n
		var d := Vector3(cos(a), 0, sin(a))
		var side := Vector3(-d.z, 0, d.x) * w
		var mid := d * radius * 0.4 + Vector3(0, h, 0)
		var tip := d * radius + Vector3(0, -1.5 * h, 0)
		for t in [[Vector3.ZERO, mid + side, mid - side], [mid + side, tip, mid - side]]:
			for tri in [t, [t[0], t[2], t[1]]]:
				for v in tri:
					st.set_normal(Vector3.UP)
					st.add_vertex(v)
	return st.commit()


static func _make_far_tree(kind: int, mat: Material) -> ArrayMesh:
	var c: Array = KINDS[kind][1]
	var h: float = c[2] - c[1]
	var canopy: Mesh
	if c[0] == "fan":
		canopy = _fronds(5, c[3], h)
	elif c[0] == "dome":
		canopy = _dome(6, c[3], h)
	elif c[0] == "cone":
		var cone := CylinderMesh.new()
		cone.top_radius = 0.0
		cone.bottom_radius = c[3]
		cone.height = h
		cone.radial_segments = 6
		cone.rings = 0
		cone.cap_top = false
		cone.cap_bottom = false
		canopy = cone
	else:
		var ball := SphereMesh.new()
		ball.radius = c[3]
		ball.height = h
		ball.radial_segments = 6
		ball.rings = 2
		canopy = ball
	var st := SurfaceTool.new()
	# The canopy reaches down to the ground: no trunk to draw at this distance.
	st.append_from(canopy, 0, Transform3D(Basis(), Vector3(0, c[1] if c[0] == "fan" else c[1] + h / 2.0, 0)))
	var mesh := st.commit()
	mesh.surface_set_material(0, mat)
	return mesh


static func _make_tree(kind: int) -> ArrayMesh:
	var spec: Array = KINDS[kind]
	var trunk_h: float = spec[0]
	var c: Array = spec[1]
	var mesh := ArrayMesh.new()
	var trunk := CylinderMesh.new()
	trunk.top_radius = 0.12 if kind == 2 else 0.18
	trunk.bottom_radius = 0.22 if kind == 2 else 0.3
	trunk.height = trunk_h + 0.5
	trunk.radial_segments = 6
	trunk.rings = 1
	trunk.cap_top = false
	trunk.cap_bottom = false
	var canopy: Mesh
	var h: float = c[2] - c[1]
	if c[0] == "fan":
		canopy = _fronds(8, c[3], h)
	elif c[0] == "dome":
		canopy = _dome(7, c[3], h)
	elif c[0] == "cone":
		var cone := CylinderMesh.new()
		cone.top_radius = 0.0
		cone.bottom_radius = c[3]
		cone.height = h
		cone.radial_segments = 7
		cone.rings = 2
		cone.cap_top = false
		canopy = cone
	else:
		var ball := SphereMesh.new()
		ball.radius = c[3]
		ball.height = h
		ball.radial_segments = 8
		ball.rings = 4
		canopy = ball
	var parts := [
		[trunk, Transform3D(Basis(), Vector3(0, trunk.height / 2.0, 0)), TRUNK],
		[canopy, Transform3D(Basis(), Vector3(0, c[1] if c[0] == "fan" else c[1] + h / 2.0, 0)), spec[2]],
	]
	for p in parts:
		var st := SurfaceTool.new()
		st.append_from(p[0], 0, p[1])
		st.commit(mesh)
		mesh.surface_set_material(mesh.get_surface_count() - 1, _tree_material(p[2], false))
	return mesh


## The roof clutter's models (iaf_avionics::scenery::RoofItem order: heater, tank, box), our own, each standing on its
## origin over its shade on the roof; scenery_roof.gdshader tints them by the instance colour. Vertex alpha picks the
## material: 0 the collectors' glass, 0.25 galvanised steel, 0.5 the shade, 1 paint.
static func roof_mesh(item: int) -> ArrayMesh:
	if _roof_meshes.is_empty():
		var m := ShaderMaterial.new()
		m.shader = load(ROOF_SHADER)
		m.set_shader_parameter("far_m", ROOF_ITEMS)
		m.set_shader_parameter("grow_m", ROOF_GROW)
		for k in 3:
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			# Flat normals: smooth ones (group 0) bend a box's sides up to the sky and light it pale.
			st.set_smooth_group(-1)
			var shade := Color(0, 0, 0, 0.5)
			match k:
				0:  # a 2 × 1 m collector tilted 40° to the south (+z), its frame, a 1.6 m tank behind its top
					var glass := Color(0.05, 0.06, 0.08, 0.0)
					_quad(
						st,
						[
							Vector3(-1, 0.3, 0.5),
							Vector3(1, 0.3, 0.5),
							Vector3(1, 0.95, -0.27),
							Vector3(-1, 0.95, -0.27)
						],
						glass
					)
					_quad(
						st,
						[Vector3(1, 0.3, 0.5), Vector3(-1, 0.3, 0.5), Vector3(-1, 0.0, 0.5), Vector3(1, 0.0, 0.5)],
						Color(0.75, 0.76, 0.78, 0.25)
					)
					_quad(
						st,
						[
							Vector3(-1, 0.95, -0.27),
							Vector3(1, 0.95, -0.27),
							Vector3(1, 0.0, -0.27),
							Vector3(-1, 0.0, -0.27)
						],
						Color(0.75, 0.76, 0.78, 0.25)
					)
					_prism(st, Vector3(-0.8, 1.2, -0.55), Vector3(1.6, 0, 0), 0.3, 6, Color(0.95, 0.95, 0.93))
					_flat(st, Vector2(1.05, 0.55), Vector2(-1.05, -0.9), shade)
				1:  # a tank 1.1 m across, 1.2 m tall
					_prism(st, Vector3.ZERO, Vector3(0, 1.2, 0), 0.55, 8, Color.WHITE)
					_flat(st, Vector2(0.68, 0.68), Vector2(-0.68, -0.68), shade)
				2:  # a unit box (the instance scales it)
					_prism(st, Vector3.ZERO, Vector3(0, 1, 0), 0.7071, 4, Color.WHITE)
					_flat(st, Vector2(0.6, 0.6), Vector2(-0.6, -0.6), shade)
			st.generate_normals()
			var mesh := st.commit()
			mesh.surface_set_material(0, m)
			_roof_meshes.append(mesh)
	return _roof_meshes[item]


## A flat quad 4 cm over the roof from corner `a` (x, z) to `b`.
static func _flat(st: SurfaceTool, a: Vector2, b: Vector2, col: Color) -> void:
	_quad(st, [Vector3(b.x, 0.04, b.y), Vector3(a.x, 0.04, b.y), Vector3(a.x, 0.04, a.y), Vector3(b.x, 0.04, a.y)], col)


## A quad, front faces clockwise seen from its front.
static func _quad(st: SurfaceTool, p: Array, col: Color) -> void:
	for k in [0, 1, 2, 0, 2, 3]:
		st.set_color(col)
		st.add_vertex(p[k])


## A closed prism of `seg` sides, radius `r`, from `a` along `axis` (upright or along x), its sides turned so a
## four-sided one is a box; flat-shaded (generate_normals on unshared vertices).
static func _prism(st: SurfaceTool, a: Vector3, axis: Vector3, r: float, seg: int, col: Color) -> void:
	var up := axis.normalized()
	var u := Vector3.RIGHT if absf(up.x) < 0.5 else Vector3.UP
	var v := up.cross(u)
	u = v.cross(up)
	var ring := []
	for s in seg:
		var th := TAU * (s + 0.5) / seg
		ring.append((u * cos(th) + v * sin(th)) * r)
	var b := a + axis
	for s in seg:
		var p: Vector3 = ring[s]
		var q: Vector3 = ring[(s + 1) % seg]
		_quad(st, [a + q, a + p, b + p, b + q], col)
		for t in [[b, b + p, b + q], [a, a + q, a + p]]:
			for x in t:
				st.set_color(col)
				st.add_vertex(x)


func _ready() -> void:
	var id := ""
	for l in terrain.layers:
		if survey(String(l)):
			id = String(l)
			break
	modern = id == "mapi2015_modern"
	_span = terrain._span(1) * terrain.m_per_unit
	for k in cells_for(id).merged(theatre_cells("israel")):
		_cells[k] = {"state": "wait"}
	for l in terrain.layers:
		if sentinel(String(l)):
			modern_outside = String(l) == "sentinel2_modern"
			_outside = theatre_cells("outside")
	for k in _outside:
		_cells[k] = {"state": "wait"}
	for d in Settings.extra_scenery_dirs():
		var path: String = Settings.converted(d)
		for ij in Settings.load_json(path.path_join("theatre.json")).get("israel", []):
			var k := Vector2i(int(ij[0]), int(ij[1]))
			_cells[k] = {"state": "wait"}
			_cell_dirs[k] = path


## The cells in the square of cells within `radius` m of `at` (the grid is linear in Godot x / z): a pass over every
## cell of the layer (≈ 4 000) took 8–19 ms in _reselect, 35–45 ms in ground_ready (the loading calls it three times a
## frame).
func _around(at: Vector3, radius: float) -> Array:
	var o := _corner(Vector2i.ZERO)
	var r := ceili(radius / _span)
	var c := Vector2i(floori((at.x - o.x) / _span), floori((at.z - o.y) / _span))
	var out := []
	for i in range(c.x - r, c.x + r + 1):
		for j in range(c.y - r, c.y + r + 1):
			if _cells.has(Vector2i(i, j)):
				out.append(Vector2i(i, j))
	return out


## A cell's north-west corner (Godot x, z).
func _corner(k: Vector2i) -> Vector2:
	var p: Vector3 = terrain.terrain_to_godot(k.x * terrain._span(1), k.y * terrain._span(1))
	return Vector2(p.x, p.z)


func _dist(k: Vector2i, f: Vector3) -> float:
	var r := Rect2(_corner(k), Vector2(_span, _span))
	var q := Vector2(f.x, f.z)
	return q.distance_to(q.clamp(r.position, r.end))


func _process(_delta: float) -> void:
	if terrain.focus == null:
		return
	_finish_jobs()
	var fp: Vector3 = terrain.focus_at()
	# An F-key view on a far unit: the cells around that camera too (the jet's stay: its roofs and trees are solid).
	var away = terrain.away_view()
	_view = away if away != null else fp
	var now := Time.get_ticks_msec()
	if (
		fp.distance_to(_last_focus) > RESELECT_M
		or _view.distance_to(_last_view) > RESELECT_M
		or now - _last_select > RESELECT_MS
	):
		_reselect(fp)
	_build_some(fp)
	if draw:
		if now - _last_damage > DAMAGE_MS:
			_last_damage = now
			_refresh_damage()
		if night != _night_shown:
			_night_shown = night
			for m in _materials:
				m.set_shader_parameter("night", night)
		var cam := get_viewport().get_camera_3d()
		if cam != null:
			var px_m: float = get_viewport().get_visible_rect().size.y * cam.get_camera_projection().y.y / 2.0
			var pm := snappedf(PARAPET / PARAPET_PX * px_m, 50.0)
			if pm != _parapet_m:
				_parapet_m = pm
				for m in _materials:
					m.set_shader_parameter("parapet_m", pm)
		_light_cells()


func _reselect(fp: Vector3) -> void:
	_last_focus = fp
	_last_view = _view
	_last_select = Time.get_ticks_msec()
	var want := []
	_mutex.lock()
	var busy := _busy.merged(_results)  # cells whose result is not taken yet
	_mutex.unlock()
	# Only the cells around the focus and the ones held before.
	var around: Array = _live.duplicate()
	for at in [fp, _view]:
		for k in _around(at, RANGE + KEEP):
			if not k in around:
				around.append(k)
	_live = []
	for k in around:
		var d := minf(_dist(k, fp), _dist(k, _view))
		if d <= RANGE + KEEP:
			_live.append(k)
		if d > RANGE + KEEP and _cells[k].state in ["loaded", "preparing", "prepared", "uploading", "built"]:
			_drop(k)
		elif (
			d <= RANGE + AHEAD
			and _cells[k].state == "wait"
			and not busy.has(k)
			and (draw or not _owner.has(k) or _owns(k))
		):
			want.append([d, k])
			if _owner.has(k) and not _owns(k):
				IafScenery.drop_cell(k.x, k.y)  # with the meshes made for the other node
			_owner[k] = get_instance_id()
	want.sort()
	_mutex.lock()
	_queue = want.map(func(w): return w[1])
	_mutex.unlock()
	for id in _jobs.filter(func(t): return WorkerThreadPool.is_task_completed(t)):
		WorkerThreadPool.wait_for_task_completion(id)
		_jobs.erase(id)
	while _jobs.size() < mini(MAX_JOBS, want.size()):
		_jobs.append(WorkerThreadPool.add_task(_work, false, "scenery"))


## Worker: reads the queued cells' files into IafScenery until the queue is empty. (IafScenery.prepare makes their
## meshes on its own threads: godot-rust builds Godot arrays on the main thread only.)
func _work() -> void:
	while true:
		_mutex.lock()
		if _queue.is_empty():
			_mutex.unlock()
			return
		var k: Vector2i = _queue.pop_front()
		_busy[k] = true
		_mutex.unlock()
		# Typed: a String argument is passed by pointer (godot-rust converts a Variant only on the main thread).
		var path: String = _cell_dirs.get(k, dir())
		var ok: bool = IafScenery.load_cell(path.path_join("L1/s_%d_%d.bin" % [k.x, k.y]), k.x, k.y)
		var r = IafScenery.cell_origin(k.x, k.y) if ok else null
		_mutex.lock()
		_results[k] = r
		_busy.erase(k)
		_mutex.unlock()


func _finish_jobs() -> void:
	_mutex.lock()
	var done := _results
	_results = {}
	_mutex.unlock()
	for k in done:
		if done[k] == null:
			_cells[k] = {"state": "none"}  # no file for it (or unreadable): never retried
			var path: String = _cell_dirs.get(k, dir()).path_join("L1/s_%d_%d.bin" % [k.x, k.y])
			if FileAccess.file_exists(path):
				push_warning("scenery: cannot read %s, the flight goes on without it" % path)
		else:
			_cells[k] = {"state": "loaded", "origin": done[k]}


## Starts IafScenery making the nearest loaded cells' meshes on its threads (MAX_JOBS at once), and uploads made
## pieces (mesh chunks to UPLOAD_VERTICES, or a cell's trees), nearest cell first. The front end's preload
## (draw false) only has them made, for the flight's scenery to adopt.
func _build_some(fp: Vector3) -> void:
	var ready := []
	var waiting := []
	var preparing := 0
	for k in _live:
		if not _cells[k].state in ["wait", "none"] and not _owns(k):
			_drop(k)  # another node took it meanwhile
		var c: Dictionary = _cells[k]
		if c.state == "preparing":
			preparing += 1
			var r: int = IafScenery.prepared(k.x, k.y)
			if r == 1:
				c.state = "prepared"
			elif r == -1:
				c.state = "loaded"  # the heights under it are not loaded yet: made again later
		if c.state == "prepared" and draw:
			_start_cell(k)
		if c.state == "uploading":
			ready.append([minf(_dist(k, fp), _dist(k, _view)), k])
		elif c.state == "loaded":
			waiting.append([minf(_dist(k, fp), _dist(k, _view)), k])
	ready.sort()
	var vertices := 0
	for t in ready:
		while vertices < UPLOAD_VERTICES and _cells[t[1]].state == "uploading":
			vertices += _upload(t[1])
	waiting.sort()
	for t in waiting.slice(0, maxi(0, MAX_JOBS - preparing)):
		_cells[t[1]].state = "preparing"
		# The vertices' colours (IafScenery.prepare): Modern IAF's roofs and rings, else the shown photo's roofs.
		var m := modern_outside if _outside.has(t[1]) else modern
		var colours := 2 if Settings.scenery_ortho() else (1 if m else 0)
		IafScenery.prepare(t[1].x, t[1].y, colours, detailed(), Settings.scenery_far == "light")


## A made cell's node and material; its pieces follow (_upload).
func _start_cell(k: Vector2i) -> void:
	var c: Dictionary = _cells[k]
	c.state = "uploading"
	var root := Node3D.new()
	root.name = "Cell_%d_%d" % [k.x, k.y]
	var o: Vector3 = c.origin
	var wo: Vector2 = terrain.world_origin
	# World frame (X east, Y north, Z up) -> Godot (x east, y up, z south) relative to the terrain's origin.
	root.position = Vector3(o.x - wo.x, o.z, -(o.y - wo.y))
	add_child(root)
	c.node = root
	# A material per model (near, far): the shader's far_model is a material's uniform, not an instance uniform (Godot
	# holds those for at most 4,096 instances: a dense town's chunks ran out of them, "Too many instances using shader
	# instance variables").
	var damage: PackedByteArray = IafScenery.damage_index(k.x, k.y)
	c.mats = []
	for far in [false, true]:
		var mat := building_material(damage, _cell_dirs.has(k))
		mat.set_shader_parameter("parapet_m", _parapet_m)
		mat.set_shader_parameter("far_model", far)
		_materials.append(mat)
		c.mats.append(mat)


## One piece of a made cell: a chunk of its near or far buildings, or its trees; the cell is drawn when none is left.
## Returns the chunk's vertices (UPLOAD_VERTICES for the trees, the roof items and the cell's end: the frame's last).
func _upload(k: Vector2i) -> int:
	var c: Dictionary = _cells[k]
	var piece: Dictionary = IafScenery.take_next(k.x, k.y)
	if piece.is_empty():
		c.state = "built"
		return UPLOAD_VERTICES
	if piece.has("arrays"):
		var near: bool = piece.near
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(
			Mesh.PRIMITIVE_TRIANGLES,
			piece.arrays,
			[],
			{},
			Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
		)
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = c.mats[0 if near else 1]
		# The ranges only cull whole tiles; the shader swaps and raises each building by its own distance. Godot
		# measures a range to the mesh's centre, and no building's centre is farther from it than half the box's
		# diagonal: the mesh is drawn while any of its buildings may be.
		var reach := mesh.get_aabb().size.length() / 2.0
		mi.visibility_range_begin = 0.0 if near else NEAR - reach
		mi.visibility_range_end = (NEAR if near else RANGE) + reach
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		c.node.add_child(mi)
		# The photo under it already holds the buildings' shadows; Shadow reach Far: the near model casts them, from a
		# copy with no material: Godot draws it in the shadow pass with its depth-only material, positions only (the
		# buildings' shader moves vertices, so its own pass ran it whole: 0.15–0.3 ms over Tel Aviv). The copy's buildings
		# are the near model's to the tile's range: the shadows reach 2.5 km (terrain_view.gd _shadow_reach).
		if near and Settings.shadow_reach == "far":
			var sh := MeshInstance3D.new()
			sh.mesh = mesh
			sh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
			sh.visibility_range_end = mi.visibility_range_end
			c.node.add_child(sh)
		return mesh.surface_get_array_len(0)
	if piece.has("roofs"):
		for tile in piece.roofs:
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_colors = true
			mm.mesh = roof_mesh(int(tile[0]))
			var rows: PackedFloat32Array = tile[1]
			mm.instance_count = rows.size() / 16
			mm.buffer = rows
			var mmi := MultiMeshInstance3D.new()
			mmi.multimesh = mm
			mmi.visibility_range_end = ROOF_ITEMS + TILE_REACH
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			c.node.add_child(mmi)
	else:
		for tile in piece.trees:
			var rows: PackedFloat32Array = tile[1]
			for far in [false, true]:
				var mm := MultiMesh.new()
				mm.transform_format = MultiMesh.TRANSFORM_3D
				mm.mesh = tree_mesh(int(tile[0]), far)
				mm.instance_count = rows.size() / 12
				mm.buffer = rows
				var mmi := MultiMeshInstance3D.new()
				mmi.multimesh = mm
				# The ranges only cull whole tiles; the shader cuts each tree at its own distance.
				var near_m := foliage_near if foliage() != null else TREES_NEAR
				mmi.visibility_range_begin = maxf(0.0, near_m - TILE_REACH) if far else 0.0
				mmi.visibility_range_end = (trees_m() if far else near_m) + TILE_REACH
				mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				c.node.add_child(mmi)
	return UPLOAD_VERTICES


## The damage states of the drawn cells, when they changed (a destroyed scenery target).
func _refresh_damage() -> void:
	for k in _live:
		var c: Dictionary = _cells[k]
		if c.has("mats"):
			var d: PackedByteArray = IafScenery.damage_index(k.x, k.y)
			if d != c.mats[0].get_meta("damage"):
				for m in c.mats:
					_set_damage(m, d)


## Each live cell's buildings lit per pixel while a shown LIT_GROUP light reaches into it, else per vertex.
func _light_cells() -> void:
	var lights := []
	var fp: Vector3 = terrain.focus_at()
	for l: Light3D in get_tree().get_nodes_in_group(LIT_GROUP):
		if not l.is_visible_in_tree() or l.light_energy <= 0.0:
			continue
		var p := terrain.to_local(l.global_position)  # the cells' frame (the floating origin moves the scene)
		# Only lights that reach the live cells (the bases' floodlights pile up as the jet passes them).
		if Vector2(p.x - fp.x, p.z - fp.z).length() < RANGE + KEEP + LIT_REACH:
			lights.append([p, minf(LIT_REACH, l.omni_range if l is OmniLight3D else l.spot_range)])
	if lights.is_empty() and _lit_cells == 0:
		return
	_lit_cells = 0
	for k in _live:
		var c: Dictionary = _cells.get(k, {})
		if not c.has("mats"):
			continue
		var want := false
		for l in lights:
			if _dist(k, l[0]) < l[1]:
				want = true
				break
		if want != c.get("pixel", false):
			c.pixel = want
			for m in c.mats:
				m.shader = building_shader(want, _cell_dirs.has(k))
		_lit_cells += int(want)


func _drop(k: Vector2i) -> void:
	var c: Dictionary = _cells[k]
	if c.has("node"):
		c.node.queue_free()
	for m in c.get("mats", []):
		_materials.erase(m)
	_unload(k)
	_cells[k] = {"state": "wait"}


func _owns(k: Vector2i) -> bool:
	return _owner.get(k) == get_instance_id()


func _unload(k: Vector2i) -> void:
	if _owns(k):
		_owner.erase(k)
		IafScenery.drop_cell(k.x, k.y)


## The cells within NEAR of the focus: [their number, those not drawn yet (made or loaded, for the preload)]; one with
## no file counts as drawn.
func _near() -> Array:
	var fp: Vector3 = terrain.focus_at()
	var n := 0
	var late := []
	for k in _around(fp, NEAR):
		if _dist(k, fp) <= NEAR:
			n += 1
			var c: Dictionary = _cells[k]
			if not (c.state in ["none", "built"] or (c.state in ["loaded", "preparing", "prepared"] and not draw)):
				late.append(k)
	return [n, late]


## The near cells for terrain.gd ground_progress(): Vector2i(their number, the drawn ones).
func near_done() -> Vector2i:
	var near := _near()
	return Vector2i(near[0], near[0] - near[1].size())


## The near cells are drawn (terrain.gd ground_ready() asks last, once its own ground is there), or no more of them
## came for give_up_ms (a damaged file must not hold the start).
func ground_ready() -> bool:
	if terrain.focus == null:
		return false
	var late: Array = _near()[1]
	var now := Time.get_ticks_msec()
	if late.size() != _late_cells:
		_late_cells = late.size()
		_late_since = now
	if late.is_empty():
		return true
	if now - _late_since < give_up_ms:
		return false
	if not _gave_up:
		_gave_up = true
		push_warning(
			(
				"scenery: cells not ready, none came for %d s, the flight goes on without them: %s"
				% [give_up_ms / 1000, ", ".join(late.map(func(k): return "%s %s" % [k, _cells[k].state]))]
			)
		)
	for k in late:
		# Its mesh never came: the next cells get its place.
		if _cells[k].state == "preparing" and IafScenery.prepared(k.x, k.y) != 1:
			_unload(k)
			_cells[k] = {"state": "none"}
	return true


## The cells in IafScenery (Vector2i), drawn or not.
func loaded() -> Array:
	return _cells.keys().filter(func(k): return _cells[k].has("origin"))


func drawn() -> Array:
	return _cells.keys().filter(func(k): return _cells[k].has("node"))


## Takes over the cells another scenery node loaded (the front end's preload terrain), when it shows the same look.
func adopt(other: Node) -> void:
	other._stop_jobs()
	other._finish_jobs()
	if other.modern != modern or other.modern_outside != modern_outside:
		return
	for k in other._cells:
		var c: Dictionary = other._cells[k]
		if (
			_cells.has(k)
			and c.state in ["loaded", "preparing", "prepared", "none"]
			and (c.state == "none" or other._owns(k))
		):
			_cells[k] = c
			if c.state != "none":
				_owner[k] = get_instance_id()
		other._cells[k] = {"state": "wait"}
	_last_focus = Vector3(INF, INF, INF)


## As the terrain's (terrain.gd let_go).
func let_go() -> bool:
	_mutex.lock()
	_queue.clear()
	_mutex.unlock()
	return _jobs.all(WorkerThreadPool.is_task_completed)


func _stop_jobs() -> void:
	_mutex.lock()
	_queue.clear()
	_mutex.unlock()
	for id in _jobs:
		WorkerThreadPool.wait_for_task_completion(id)
	_jobs.clear()


func _exit_tree() -> void:
	_stop_jobs()
	_finish_jobs()
	for k in _owner.keys():
		_unload(k)
