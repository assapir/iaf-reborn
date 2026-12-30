# Airbases, Detailed (Preferences → Graphics → MORE → Airbases; docs/rendering.md §7, docs/deviations.md §2): near the
# ground, terrain.gdshader draws a procedural runway, taxiway and apron surface with markings over the nearest base's
# paved surface. The runways (ends, width, designation numbers), the AI's taxi paths and the paved-surface mask come
# from the 1998 art and iaf.ibx (`iaf-terrain airbases` → assets/converted/terrain/airbases.json, crates/iaf-tools
# airbases.rs); in Modern IAF from OpenStreetMap (`iaf-sim airbases` → the theatre's own airbases.json,
# Settings.airbases_file()). Rendering only: the flight model's runway surface stays terraintype.dat's (World scale
# Real cuts both to the real runway's width: IafBases.moved_mask, docs/world-scale.md §3.3).
extends RefCounted

const SignBoards := preload("res://shared/terrain/sign_boards.gd")
const BaseFurniture := preload("res://shared/terrain/base_furniture.gd")
const Img := preload("res://shared/util/img.gd")

## The nearest base within this distance of the camera (m, to its runways' middle) is drawn.
const RANGE := 32000.0  # the shader's paint fades out by 28 km; a base's paint reaches ≈ 4 km from its middle
## The taxi lines' half width (m): the original 0.3 m line; World scale Real 1 m, to be seen from the cockpit over the
## real-size base (docs/world-scale.md §4.3; inferred).
const TAXI_HALF_WIDTH := 0.15
const TAXI_HALF_WIDTH_REAL := 0.5
## A runway designation's letter → the shader's code (terrain.gdshader ab_letter).
const LETTERS := {"L": 1, "R": 2, "C": 3}

static var _bases := []
static var _loaded := false
static var _loaded_moved := false
static var _current := -1
static var _origin := Vector2(INF, INF)
static var _on := false
## Whether the next base is made at once (a flight's loading: apply()), not over the next frames.
static var _at_once := false
## The nearest base's taxiway signs (Modern IAF's airbases.json `signs`, sign_boards.gd board()): their node under the
## terrain, the base and origin they were placed for, and the signs still waiting for the ground's height.
static var _signs: Node3D
static var _signs_key := ""
static var _signs_waiting := []
## The nearest base's furniture (base_furniture.gd), and its rows while the ground under them loads.
static var _furniture: Node3D
static var _furniture_waiting := []
static var _fence_waiting := []
## The mask being made on a worker thread (_mask): its file and task, [] = none; then the file's texture.
static var _mask_job := []
static var _mask_made := {}
## The signs of a base met in flight are stood up in about this long a frame (ms).
const SIGNS_MS := 1.0


## The bases (airbases.json's list; [] when it was not converted).
## World scale Real: each base at its new site (IafBases.base: the runways moved at the real width, `mask_affine`,
## `centre`).
static func bases() -> Array:
	var moved := Settings.sync_bases()
	if not _loaded or moved != _loaded_moved:
		_loaded = true
		_loaded_moved = moved
		var j: Dictionary = Settings.load_json(Settings.airbases_file())
		_bases = j.get("bases", [])
		if _bases.is_empty():
			push_warning("airbases.json missing: run tools/setup-cli.sh (Airbases = Detailed draws nothing)")
		if moved:
			for i in _bases.size():
				var m: Dictionary = IafBases.base(String(_bases[i].name), _bases[i])
				if not m.is_empty():
					_bases[i] = m
	return _bases


## A base's middle (engine metres): its runways' middle, else its lineup point.
static func centre(b: Dictionary) -> Vector2:
	if b.has("centre"):
		return b.centre
	var rw: Array = b.get("runways", [])
	if rw.is_empty():
		return Vector2(b.lineup[0], b.lineup[1])
	var c := Vector2.ZERO
	for r in rw:
		c += (Vector2(r.ends[0][0], r.ends[0][1]) + Vector2(r.ends[1][0], r.ends[1][1])) * 0.5
	return c / rw.size()


## Starts making the parked jets of the base nearest the engine point `at` (a flight's start, terrain_preload.gd) on
## worker threads (BaseFurniture.make_ahead), so the flight's build finds them made.
static func make_ahead(at: Vector2) -> void:
	var best := -1
	var best_d := RANGE
	for i in bases().size():
		var d := centre(_bases[i]).distance_to(at)
		if d < best_d:
			best_d = d
			best = i
	if best < 0:
		return
	BaseFurniture.make_ahead(_bases[best].get("furniture", []))
	# Its mask image (Ramon's 3159 × 4004) decoded with its mipmaps meanwhile: _select took 0.3–0.7 s of the flight's
	# first frame with it.
	if (Settings.airbases == "detailed" or Settings.sync_bases()) and _bases[best].has("mask"):
		Img.prefetch(_mask_file(_bases[best]), true)


## Applies Settings.airbases (a flight's start, or the Graphics page during a flight).
## World scale Real: always on (a moved base has no painted runways at its new site; docs/world-scale.md §3.3).
static func apply() -> void:
	_on = Settings.airbases == "detailed" or Settings.sync_bases()
	RenderingServer.global_shader_parameter_set("terrain_airbases", 1.0 if _on else 0.0)
	_current = -1
	_at_once = true
	if not _on:
		RenderingServer.global_shader_parameter_set("airbase_info", Vector4.ZERO)


## Now and then in a flight: the player's jet `rig` and the other jets of `entities` in the nearest base's shelters get
## their shade.
static func shade_jets(rig: Node3D, entities: Dictionary) -> void:
	if not is_instance_valid(_furniture) or Engine.get_process_frames() % 15 != 0:
		return
	var jets := [rig]
	for e: Dictionary in entities.values():
		if not e.player and int(e.klass) in [2, 3, 0x1c] and is_instance_valid(e.get("node")) and e.node.visible:
			jets.append(e.node)
	BaseFurniture.shade_jets(_furniture, jets)


## Per frame with the camera's position: the nearest base's surface to the shader.
static func update_view(cam: Vector3, terrain: Node) -> void:
	if terrain == null or (not _on and not _has_signs()):
		return
	# `cam` in the shaders' frame (terrain_view.gd origin_shift): the masks are placed in it; the signs in the scene's.
	var o: Vector2 = terrain.shader_origin()
	var here := o + Vector2(cam.x, -cam.z)
	var best := -1
	var best_d := RANGE
	for i in bases().size():
		var d := centre(_bases[i]).distance_to(here)
		if d < best_d:
			best_d = d
			best = i
	var at_once := _at_once
	_at_once = false
	_update_signs(best, terrain.world_origin, terrain, at_once)
	if not _on:
		return
	if best == _current and o == _origin:
		return
	if best >= 0 and not _mask_ready(_bases[best], at_once):
		return  # the last base's paint stays until then: the next one is as far away
	_current = best
	_origin = o
	if best < 0:
		RenderingServer.global_shader_parameter_set("airbase_info", Vector4.ZERO)
		return
	_select(_bases[best], o)


## The base's mask and data textures (Godot X east, Z south, relative to the flight's world origin).
static func _select(b: Dictionary, o: Vector2) -> void:
	var m: Dictionary = b.mask
	var mask: ImageTexture = _mask_made.get(_mask_file(b))
	_mask_made.clear()
	if mask == null:
		RenderingServer.global_shader_parameter_set("airbase_info", Vector4.ZERO)
		return
	RenderingServer.global_shader_parameter_set("airbase_mask", mask)
	var w_m: float = float(m.w) * float(m.px_m)
	var h_m: float = float(m.h) * float(m.px_m)
	# The mask's uv = M · (x, z) + offset (Godot x, z from the world origin): the game point G of a scene point is
	# (X, Y) itself, or on a moved base the inverse move (mask_affine); u = (G.x − origin.x) / w, v = (origin.y − G.y) / h.
	var a := PackedFloat64Array([1, 0, 0, 0, 1, 0])
	if b.has("mask_affine"):
		a = b.mask_affine
	var gx0 := a[0] * o.x + a[1] * o.y + a[2]
	var gy0 := a[3] * o.x + a[4] * o.y + a[5]
	RenderingServer.global_shader_parameter_set(
		"airbase_mask_xf", Vector4(a[0] / w_m, -a[3] / h_m, -a[1] / w_m, a[4] / h_m)
	)
	RenderingServer.global_shader_parameter_set(
		"airbase_mask_rect", Vector4((gx0 - float(m.origin[0])) / w_m, (float(m.origin[1]) - gy0) / h_m, 0.0, 0.0)
	)
	var texels := []
	for r in b.runways:
		var e0 := _godot(r.ends[0], o)
		var e1 := _godot(r.ends[1], o)
		var d := (e1 - e0).normalized()
		var c := (e0 + e1) * 0.5
		texels.append(Color(c.x, c.y, d.x, d.y))
		texels.append(Color(e0.distance_to(e1) * 0.5, float(r.width) * 0.5, float(r.numbers[0]), float(r.numbers[1])))
		var t: Array = r.get("thresholds", [0, 0])
		var l: Array = r.get("letters", ["", ""])
		texels.append(Color(float(t[0]), float(t[1]), LETTERS.get(l[0], 0), LETTERS.get(l[1], 0)))
	var data := Image.create(maxi(texels.size(), 1), 1, false, Image.FORMAT_RGBAF)
	for i in texels.size():
		data.set_pixel(i, 0, texels[i])
	RenderingServer.global_shader_parameter_set("airbase_data", ImageTexture.create_from_image(data))
	var taxi := TAXI_HALF_WIDTH_REAL if b.has("mask_affine") else TAXI_HALF_WIDTH
	# z: the mask's texel in the mask's own metres (the taxi distance field's unit; a moved base scales the world's).
	RenderingServer.global_shader_parameter_set("airbase_info", Vector4(b.runways.size(), taxi, float(m.px_m), 0))


## Whether base `b`'s mask texture is made. A worker thread makes it (about 0.25 s: Ramon's is 3159 × 4004); `wait` for
## it (the flight's loading), as headless does (Gltf.ahead says why).
static func _mask_ready(b: Dictionary, wait: bool) -> bool:
	var file := _mask_file(b)
	# While the task runs, _mask_made is its own.
	if _mask_job.is_empty() and _mask_made.has(file):
		return true
	if _mask_job.is_empty():
		# World scale Real: the 1998 runways' paved part beyond the real width is ground (as for the flight model).
		var cut := IafBases.moved_mask(String(b.name)) if b.has("mask_affine") else PackedByteArray()
		var task := _mask_task.bind(file, Img.take(file, true), cut)
		_mask_made.clear()
		if not BaseFurniture.Gltf.ahead:
			task.call()
			return true
		_mask_job = [file, WorkerThreadPool.add_task(task, false, "base mask")]
	if not wait and not WorkerThreadPool.is_task_completed(_mask_job[1]):
		return false
	finish_mask()
	return _mask_made.has(file) or _mask_ready(b, wait)  # another base's: its own is started


## Waits for the mask being made (at exit, see Gltf.finish_ahead).
static func finish_mask() -> void:
	if not _mask_job.is_empty():
		WorkerThreadPool.wait_for_task_completion(_mask_job[1])
		_mask_job = []


## The mask `file` (`img`: decoded ahead, or null) as a texture with its mipmaps, `cut` in place of its pixels where it
## holds as many. RGBA8, which the GPU has: from RGB8 the upload converts it on the main thread.
static func _mask_task(file: String, img: Image, cut: PackedByteArray) -> void:
	if img == null:
		img = Img.load_image(file, true)
	if img != null and not img.is_empty() and cut.size() == 3 * img.get_width() * img.get_height():
		img = Image.create_from_data(img.get_width(), img.get_height(), false, Image.FORMAT_RGB8, cut)
	var tex: ImageTexture = null
	if img != null and not img.is_empty():
		img.convert(Image.FORMAT_RGBA8)
		if not img.has_mipmaps():
			img.generate_mipmaps()
		tex = ImageTexture.create_from_image(img)
	_mask_made[file] = tex  # read once the task is waited for


## Base `b`'s mask image file.
static func _mask_file(b: Dictionary) -> String:
	return Settings.converted("terrain".path_join(String(b.mask.file)))


## Engine metres [X, Y] → Godot (x, z) relative to the world origin.
static func _godot(p: Array, o: Vector2) -> Vector2:
	return Vector2(float(p[0]) - o.x, -(float(p[1]) - o.y))


static func _has_signs() -> bool:
	return bases().any(func(b): return not b.get("signs", []).is_empty() or not b.get("furniture", []).is_empty())


## The signs of base `best` (−1: none) under `terrain`, placed again when the base or the world origin changes; each
## stands on the ground once its height is loaded, `at_once` or SIGNS_MS of them a frame.
static func _update_signs(best: int, o: Vector2, terrain: Node, at_once: bool) -> void:
	var key := "%d %s %s" % [best, terrain.shader_origin(), terrain.get_instance_id()]
	if key != _signs_key:
		_signs_key = key
		if is_instance_valid(_signs):
			_signs.queue_free()
		_signs = null
		_signs_waiting = []
		if is_instance_valid(_furniture):
			_furniture.queue_free()
		_furniture = null
		_furniture_waiting = _bases[best].get("furniture", []) + BaseFurniture.cables(_bases[best]) if best >= 0 else []
		_fence_waiting = []
		for f: Dictionary in _furniture_waiting:
			if f.has("line"):
				_fence_waiting = f.line
		if best >= 0 and not _bases[best].get("signs", []).is_empty():
			_signs = Node3D.new()
			_signs.name = "TaxiSigns"
			terrain.add_child(_signs)
			_signs_waiting = _bases[best].signs.duplicate()
	if not _furniture_waiting.is_empty():
		var f = BaseFurniture.build(_furniture_waiting, o, terrain, String(_bases[best].get("icao", "")), _furniture)
		if f != null and _furniture == null:
			_furniture = f
			terrain.add_child(_furniture)
		if f != null and f.has_meta(BaseFurniture.DONE):
			_furniture_waiting = []
	if is_instance_valid(_furniture) and not _fence_waiting.is_empty():
		var fence := BaseFurniture.fence(_fence_waiting, o, terrain)
		if fence != null:
			_furniture.add_child(fence)
			_fence_waiting = []
	if is_instance_valid(_furniture) and Engine.get_process_frames() % 15 == 0:
		BaseFurniture.light_insides(_furniture)
	if _signs_waiting.is_empty() or not is_instance_valid(_signs):
		return
	var left := []
	var until := Time.get_ticks_usec() + int(SIGNS_MS * 1000.0)
	for s: Dictionary in _signs_waiting:
		if not at_once and Time.get_ticks_usec() > until:
			left.append(s)
			continue
		var p := _godot(s.at, o)
		var h = terrain.height_at(Vector3(p.x, 0, p.y))
		if h == null:
			left.append(s)
			continue
		_signs.add_child(sign_node(s, o, float(h)))
	_signs_waiting = left


## The sign `s` of airbases.json (sign_boards.gd board()) stood at ground height `h` for world origin `o`: its face
## (local +Z) looks along the grid heading `facing`, toward the jet that reads it.
static func sign_node(s: Dictionary, o: Vector2, h: float) -> Node3D:
	var p := _godot(s.at, o)
	var n := SignBoards.board(s.panels)
	var f := deg_to_rad(float(s.facing))
	n.position = Vector3(p.x, h, p.y)
	# Local +Z along the grid heading `facing`: Godot (sin, 0, −cos).
	n.rotation.y = atan2(sin(f), -cos(f))
	return n
