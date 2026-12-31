# Runtime loading of the converted glTF models (objects, aircraft, weapons, the viewer).
extends RefCounted

const Img := preload("res://shared/util/img.gd")
const ModelDetail := preload("res://shared/util/model_detail.gd")
const RealLook := preload("res://shared/util/real_look.gd")
## The Settings autoload's script, for its statics: tests preload this before the autoloads exist.
const SettingsBase := preload("res://shared/settings.gd")

## The renderer's OBJECT DETAIL level 1..3 (1 − ftol(−2·slider), FUN_004d8ce0 → 0x7d1924), set by the flight
## scene before it loads models. Besides the LOD switch (terrain_view.gd) it sets the render states of every
## object (FUN_0040bd90): level 1 point-sampled textures (D3D TEXTUREMAG / MIN = NEAREST), level 3 specular.
static var object_level := 3


static func detail_level(slider: float) -> int:
	return clampi(1 + floori(2.0 * slider + 1e-4), 1, 3)


## Parses a glTF file: [GLTFDocument, GLTFState], or null when missing / unreadable. Godot's runtime
## glTF import creates the textures without mipmaps, so a model seen from afar samples its full-size
## texture and shimmers while the camera moves; every texture gets mipmaps and anisotropic filtering.
static func open(path: String) -> Variant:
	var parsed = _take_parsed(path)
	if parsed == null:
		parsed = _parse(path)
	if parsed.is_empty():
		return null
	for t in parsed[1].get_meta("s3tc", []):  # Img.compress_s3tc marked them on a worker thread
		Img.compress_s3tc(t[1])
		t[0].set_image(t[1])
	parsed[1].remove_meta("s3tc")
	if parsed[1].get_meta("level") != object_level:
		_set_materials(parsed[1], path)  # parsed ahead at another OBJECT DETAIL level, or a texture left to read back
	return parsed


## The file's glTF parsed ([doc, state], [] when missing / unreadable), ready for open(): its images decoded, its
## textures created, its materials set for the OBJECT DETAIL level (_set_materials); a detailed model's LODs and meshes
## made. On a worker thread for parse_ahead, so the main thread only takes the result.
static func _parse(path: String) -> Array:
	var r := _parse_file(path)
	if r.is_empty():
		return r
	var state: GLTFState = r[1]
	state.set_meta("path", path)
	_set_materials(state, path)
	if SettingsBase.project_folder() == "modern-iaf":
		RealLook.shade(state, path)
	if is_detailed(path):
		for gm: GLTFMesh in state.get_meshes():
			gm.mesh.generate_lods(25.0, 60.0, [])
			gm.mesh.get_mesh()  # kept by the ImporterMesh: generate_scene() takes it
	return r


## The file read: its base colour images decoded by _own_textures, the other textures (a detailed model's normal and
## ORM maps, embedded) as Godot's import makes them.
static func _parse_file(path: String) -> Array:
	var file := SettingsBase.readable(path)  # `path` stays the name the model is known by (is_detailed, the dirs below)
	if not FileAccess.file_exists(file):
		return []
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	if path.get_extension() != "glb":  # a .glb embeds its images
		state.handle_binary_image_mode = GLTFState.HANDLE_BINARY_IMAGE_MODE_DISCARD_TEXTURES
		if doc.append_from_file(file, state) != OK:
			return []
	if state.json.is_empty() or state.json.get("images", []).any(func(im): return not im.has("uri")):
		doc = GLTFDocument.new()
		state = GLTFState.new()
		if doc.append_from_file(file, state) != OK:
			return []
	_own_textures(state, path.get_base_dir())
	return [doc, state]


## Each material's settings for the OBJECT DETAIL level (object_level, recorded as the state's "level"): its texture
## filter, its specular, its key for Model detail, and its base colour texture mipmapped. A texture _own_textures did
## not make is read back from the GPU for that, on the main thread only (a worker would wait for its frame).
static func _set_materials(state: GLTFState, path: String) -> void:
	var main := OS.get_thread_caller_id() == OS.get_main_thread_id()
	var level := object_level
	var done := {}
	var mats := state.get_materials()
	for i in mats.size():
		var bm := mats[i] as BaseMaterial3D
		if bm == null:
			continue
		# The same material in every parse of the file (Model detail shares its materials by it).
		bm.set_meta("model_key", "%d:%s#%d" % [object_level, path, i])
		bm.texture_filter = (
			BaseMaterial3D.TEXTURE_FILTER_NEAREST
			if object_level == 1
			else BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		)
		if object_level < 3:
			bm.metallic_specular = 0.0  # SPECULARENABLE off
		var t := bm.albedo_texture
		if t == null or t.has_meta("mipmapped"):
			continue
		if not main:
			level = -1  # open() finishes it
			continue
		if not done.has(t):
			var img := t.get_image()
			if img != null and not img.has_mipmaps() and not img.is_compressed():
				img.generate_mipmaps()
				done[t] = ImageTexture.create_from_image(img)
			else:
				done[t] = t
		bm.albedo_texture = done[t]
	state.set_meta("level", level)


## Gives each material its base colour and emission textures from their images (files beside the model, or embedded in
## the .glb), mipmapped (marked "mipmapped" for _set_materials); a .gltf's normal and metallic / roughness maps (images
## beside it, discarded by the parse) the same way (the F-35I's skin, docs/f35i.md §5.1).
static func _own_textures(state: GLTFState, dir: String) -> void:
	var json_mats: Array = state.json.get("materials", [])
	var made := {}
	var embedded := _made_by_setup(dir + "/")  # its maps are in the .glb: the parse has them uncompressed
	var mats := state.get_materials()
	for i in mini(mats.size(), json_mats.size()):
		var bm := mats[i] as BaseMaterial3D
		if bm == null:
			continue
		var pbr: Dictionary = json_mats[i].get("pbrMetallicRoughness", {})
		var t = _own_texture(state, pbr.get("baseColorTexture", {}).get("index"), dir, made, bm.albedo_texture)
		if t != null:
			bm.albedo_texture = t
		if bm.emission_texture != null:  # the Baz's baked fill (modern-iaf/docs/cockpit.md §5.5)
			var glow = json_mats[i].get("emissiveTexture", {}).get("index")
			bm.emission_texture = _own_texture(state, glow, dir, made, bm.emission_texture)
		if bm.normal_texture == null or embedded:
			t = _own_texture(state, json_mats[i].get("normalTexture", {}).get("index"), dir, made, null, true)
			if t != null:
				bm.normal_enabled = true
				bm.normal_texture = t
		if bm.roughness_texture == null or embedded:
			t = _own_texture(state, pbr.get("metallicRoughnessTexture", {}).get("index"), dir, made, null)
			if t != null:
				bm.roughness_texture = t
				bm.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
				bm.metallic_texture = t
				bm.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE
				if bm.ao_texture != null:  # the same image's red
					bm.ao_texture = t
		# A material's own specular level (0.5 default; the F-35I's coating, docs/f35i.md §5.1): glTF has no core field.
		var extras: Dictionary = json_mats[i].get("extras", {})
		if extras.has("specular"):
			bm.metallic_specular = float(extras.specular)
		if extras.has("wear"):  # how much of the jets' shared wear its paint takes (model_detail.gd dressed())
			bm.set_meta("wear", float(extras.wear))
	# The parse's own textures of the images made here (a .glb's, uncompressed and without mipmaps: the Ra'am's 4096
	# atlas 67 MB) let go, so only ours stay in video memory; a material still using one keeps it.
	var images := state.get_images()
	for src in made:
		if made[src] != null and made[src].has_meta("mipmapped") and src >= 0 and src < images.size():
			images[src] = null
	state.set_images(images)


## The texture of glTF texture index `ti` (null for none), made once per image (`made`): its image decoded and
## mipmapped, compressed for the folders that are; `parsed` when the image does not decode.
static func _own_texture(state: GLTFState, ti, dir: String, made: Dictionary, parsed: Texture2D, normal := false):
	var images: Array = state.json.get("images", [])
	if ti == null or int(ti) >= state.json.get("textures", []).size():
		return null
	var src := texture_source(state, int(ti))
	if made.has(src):
		return made[src]
	made[src] = parsed  # as parsed (null with the textures discarded) unless decoded here
	var img := _image(state, images[src], dir) if src >= 0 and src < images.size() else null
	if img == null:
		return parsed
	if not img.has_mipmaps() and not img.is_compressed():
		img.generate_mipmaps(normal)
	if (
		(
			dir + "/" in [STORES_DIR, MIG29_DIR, YAK130_DIR, COCKPIT3D_DIR, F35I_DIR]
			or _made_by_setup(dir + "/")
			or UNITS.values().any(func(u): return u.get_base_dir() == dir)
		)
		and RenderingServer.has_os_feature("s3tc")
	):
		Img.compress_s3tc(img, normal)  # the CPU encoder (rendering.md §1.5), ≈ 3 ms a 512² image
	made[src] = ImageTexture.create_from_image(img)
	made[src].set_meta("mipmapped", true)
	if img.has_meta("s3tc"):  # a release bundle on a worker: compressed in open(), on the main thread
		var later: Array = state.get_meta("s3tc", [])
		later.append([made[src], img])
		state.set_meta("s3tc", later)
	return made[src]


## The glTF image index of texture index `ti` (its KHR_texture_basisu source first), -1 for none.
static func texture_source(state: GLTFState, ti: int) -> int:
	var textures: Array = state.json.get("textures", [])
	if ti < 0 or ti >= textures.size():
		return -1
	var tex: Dictionary = textures[ti]
	return int(tex.get("extensions", {}).get("KHR_texture_basisu", tex).get("source", -1))


## A glTF image: its file in `dir`, or its buffer view (PNG, JPEG, KTX2); null when unreadable.
static func _image(state: GLTFState, im: Dictionary, dir: String) -> Image:
	if im.has("uri"):
		return Image.load_from_file(SettingsBase.readable(dir.path_join(String(im.uri).uri_decode())))
	if not im.has("bufferView") or int(im.bufferView) >= state.get_buffer_views().size():
		return null
	var bytes: PackedByteArray = state.get_buffer_views()[int(im.bufferView)].load_buffer_view_data(state)
	var img := Image.new()
	var err := ERR_FILE_UNRECOGNIZED
	match String(im.get("mimeType", "")):
		"image/ktx2":
			err = img.load_ktx_from_buffer(bytes)
		"image/png":
			err = img.load_png_from_buffer(bytes)
		"image/jpeg":
			err = img.load_jpg_from_buffer(bytes)
	return img if err == OK else null


## Models parsed ahead on worker threads (parse_ahead): full path -> task id, then -> _parse()'s result.
static var _ahead_tasks := {}
static var _ahead := {}
static var _ahead_lock := Mutex.new()
## Dropped parses still running (drop_ahead): task id -> full path; their results are discarded once done.
static var _stale := {}


## Starts parsing the models at the full `paths` on worker threads (low priority), so model() / object() only finish
## them (the mission screens and the flight's loading screen: the mission's models, ≈ 20–240 ms each; a detailed model
## ≈ 0.4 s with its LODs). A model already opened, or with a detailed stand-in (pass the stand-in), is skipped.
static func parse_ahead(paths: Array) -> void:
	for p in paths:
		if not _objects.has("%d:%s" % [object_level, p]) and detailed(p) == "":
			parse_file_ahead(p)


## Whether models parse ahead on worker threads. Not headless (the dummy renderer, tests): its texture store is not
## thread-safe, so a worker's texture racing the main thread's broke a start now and then ("Initializing already
## initialized RID", 2026-11-11); open() parses on the main thread instead. test_terrain_preload sets it to test the
## workers.
static var ahead := DisplayServer.get_name() != "headless"


## parse_ahead() of a file for open(path).
static func parse_file_ahead(path: String) -> void:
	if not ahead:
		return
	if not _ahead_tasks.has(path):
		_ahead_tasks[path] = WorkerThreadPool.add_task(_parse_task.bind(path), false, "glTF parse")


## True when parse_ahead's work for the full path `p` is done or was never asked for.
static func parsed_ahead(p: String) -> bool:
	return not _ahead_tasks.has(p) or WorkerThreadPool.is_task_completed(_ahead_tasks[p])


## Drops the parses ahead that nobody took, but for the full paths in `keep` (a new mission or jet chosen, the flight
## started): finished ones at once, running ones once they finish (later calls). The memory stays one mission's.
static func drop_ahead(keep: Array = []) -> void:
	var kept := {}
	for p in keep:
		kept[p] = true
	for p in _ahead_tasks.keys():
		if not kept.has(p):
			_stale[_ahead_tasks[p]] = p  # keyed by task: a path dropped twice keeps both tasks
			_ahead_tasks.erase(p)
	for t in _stale.keys():
		if WorkerThreadPool.is_task_completed(t):
			WorkerThreadPool.wait_for_task_completion(t)
			var p: String = _stale[t]
			_stale.erase(t)
			if not _ahead_tasks.has(p):  # asked for again meanwhile: that task's result stays
				_ahead_lock.lock()
				_ahead.erase(p)
				_ahead_lock.unlock()


## Waits for every parse ahead still running and drops the results nobody took. At exit (Settings): a low-priority
## pool task still queued at the quit hangs Godot 4.7.2's exit for good (docs/rendering.md §1.5, "Pool tasks at
## exit"), so every pool task the game posts is waited for before it.
static func finish_ahead() -> void:
	for t in _ahead_tasks.values() + _stale.keys():
		WorkerThreadPool.wait_for_task_completion(t)
	_ahead_tasks.clear()
	_stale.clear()
	_ahead_lock.lock()
	_ahead.clear()
	_ahead_lock.unlock()


static func _parse_task(full: String) -> void:
	var r := _parse(full)
	_ahead_lock.lock()
	_ahead[full] = r
	_ahead_lock.unlock()


## parse_ahead's result for `path`, null when it was not asked for or is not done yet: then the caller parses it
## itself and the task's result is dropped (a queued task may wait behind the whole mission's models).
static func _take_parsed(path: String) -> Variant:
	if not _ahead_tasks.has(path):
		return null
	if not WorkerThreadPool.is_task_completed(_ahead_tasks[path]):
		drop_ahead(_ahead_tasks.keys().filter(func(p): return p != path))
		return null
	WorkerThreadPool.wait_for_task_completion(_ahead_tasks[path])
	_ahead_tasks.erase(path)
	_ahead_lock.lock()
	var r = _ahead.get(path, [])
	_ahead.erase(path)
	_ahead_lock.unlock()
	return r


## open() of a converted object model (path under converted/objects), cached per OBJECT DETAIL level; with
## Models: Detailed its detailed model when there is one (detailed()) and `allow_detailed`.
static var _objects := {}


static func object(path: String, allow_detailed := true) -> Variant:
	var hd := detailed(path) if allow_detailed else ""
	if hd != "":
		return model(hd)
	return model(objects_path(path))


## The full path of a converted object model (path under converted/objects); a model of ours the install lacks
## (STAND_INS) gives the original model standing in for it.
static func objects_path(path: String) -> String:
	if path.begins_with("res://"):
		return path  # a model of ours in the repo (a unit record's, UNITS)
	return _settings().converted("objects".path_join(STAND_INS.get(path, path)))


## The modern weapons' stores (ours, shared/weapons/modern_weapons.gd): model paths no install has, drawn as the
## original store they stand in for with Models: Original, as their own detailed model (STORES) with Models: Detailed.
const STAND_INS := {
	"weapons/sufa/aim9x_m.gltf": "weapons/aim9/aim9_m.gltf",
	"weapons/sufa/gbu31_m.gltf": "weapons/mk84lb/mk84lb_m.gltf",
	"weapons/sufa/gbu31v3_m.gltf": "weapons/mk84lb/mk84lb_m.gltf",
	"weapons/sufa/gbu38_m.gltf": "weapons/mk82lb/mk82lb_m.gltf",
	"weapons/sufa/pyth5_m.gltf": "weapons/pthon4/pthon4_m.gltf",
	"weapons/sufa/pyth4_m.gltf": "weapons/pthon4/pthon4_m.gltf",
	"weapons/sufa/gbu32_m.gltf": "weapons/mk83lb/mk83lb_m.gltf",
	"weapons/sufa/gbu39_m.gltf": "weapons/mk82/mk82_m.gltf",
	"weapons/sufa/spice1000_m.gltf": "weapons/mk83lb/mk83lb_m.gltf",
	"weapons/sufa/spice2000_m.gltf": "weapons/mk84lb/mk84lb_m.gltf",
	"weapons/sufa/gbu28_m.gltf": "weapons/mk84lb/mk84lb_m.gltf",
	"weapons/sufa/f15ftk610_m.gltf": "weapons/f16ftk/f16ftk_m.gltf",
	"weapons/sufa/ecmpod_m.gltf": "weapons/ecmpod/ecmpod_m.gltf",
	"weapons/sufa/ell8222_m.gltf": "weapons/ecmpod/ecmpod_m.gltf",
	"weapons/sufa/litening_m.gltf": "weapons/flrpod/flrpod_m.gltf",
	"weapons/sufa/lantirn_m.gltf": "weapons/flrpod/flrpod_m.gltf",
	"weapons/sufa/pathfinder_m.gltf": "weapons/flrpod/flrpod_m.gltf",
}


## The original model of `path` (under converted/objects, STAND_INS followed) is there: the 1998 game's install;
## Modern IAF has none. A quiet probe.
static func has_original(path: String) -> bool:
	return _settings().has_converted("objects".path_join(STAND_INS.get(path, path)))


## open() of the model at the full `path`, cached per OBJECT DETAIL level: every unit and jet of a type shares it.
static func model(path: String) -> Variant:
	var key := "%d:%s" % [object_level, path]
	if not _objects.has(key):
		_objects[key] = open(path)
	return _objects[key]


## The autoload by node: this script also loads before the autoloads exist (tests preload it).
static func _settings() -> Node:
	return Engine.get_main_loop().root.get_node("Settings")


## Detailed models (ours, Graphics → MORE → Models: Detailed; docs/aircraft-models.md): the original model's
## file -> our model: in the repo (res://, GPL: tools/f16/rig.py, the MiG-29 iaf-convert mig29-detailed, §7) or made
## by setup under assets/ (the F-15, §6).
## Each model falls back on the original on its own (the F-15 also when setup could not download its sources).
const DETAILED := {
	"f16_h.gltf": "res://shared/extra/models/f16/f16d.glb",
	"f15_h.gltf": "models/f15/f15c.glb",
	"mig29_h.gltf": MIG29_DIR + "mig29.glb",
	# The Yak-130 (Modern IAF's, its own plane yak130; GPL, iaf-convert yak130-detailed).
	"yak130_h.gltf": YAK130_DIR + "yak130.glb",
}
## The MiG-29's folder: its PNG textures are compressed at the parse, as the stores'.
const MIG29_DIR := "res://shared/extra/models/mig29/"
## The Yak-130's: its PNG textures compressed at the parse too.
const YAK130_DIR := "res://shared/extra/models/yak130/"
## The detailed stores (GPL, tools/stores/build.gd; docs/aircraft-models.md §5), as DETAILED. Their textures are
## compressed (BC1) at the parse.
const STORES_DIR := "res://shared/extra/models/stores/"
## The F-16's 3D cockpit (cockpit/cockpit3d.gd): its textures compressed (BC1 / BC3) at the parse too.
const COCKPIT3D_DIR := "res://shared/extra/models/cockpit3d/"
## The F-35I (its skin's colour, normal and metallic / roughness maps, docs/f35i.md §5.1): compressed the same way.
const F35I_DIR := "res://shared/extra/planes/f35i/"
## Modern IAF's enemy units (CC BY 4.0, docs/credits.md; tools/enemy_models/convert.py; the S-300's truck radars
## ours, tools/enemy_models/radars.py: true size, nose along −Z, on the ground at the footprint's middle): a site
## part's or drone's placed name -> its model (air_defence.gd, drones.gd; a name without one keeps its stand-in shape).
## "T-72" is placed by no site: its unit record (target_t72, as the Ural's target_ural) names the file as its "model"
## (modern-iaf/data/db/units); listed here so that every enemy model is parsed with LODs and its textures compressed
## as the stores'.
const UNITS := {
	"5P85TE2": "res://shared/extra/models/s300_5p85/s300_5p85.glb",
	"30N6E2 RADAR MAST": "res://shared/extra/models/radar_30n6e/radar_30n6e.glb",
	"96L6E RADAR": "res://shared/extra/models/radar_96l6e/radar_96l6e.glb",
	"64N6E2 RADAR": "res://shared/extra/models/radar_64n6e2/radar_64n6e2.glb",
	"30N6E2 RADAR": "res://shared/extra/models/radar_30n6e2/radar_30n6e2.glb",
	"54K6E2": "res://shared/extra/models/ural4320/ural4320.glb",
	"9A331 TOR RADAR": "res://shared/extra/models/tor_m1/tor_m1.glb",
	"ZSU-23-4": "res://shared/extra/models/zsu23_4/zsu23_4.glb",
	# Shoulder-fired teams and the enemy sites' missiles (ours, tools/enemy_models/manpads.py, missiles.py).
	"9K32M STRELA-2M": "res://shared/extra/models/strela_team/strela_team.glb",
	"9K38 IGLA": "res://shared/extra/models/igla_team/igla_team.glb",
	"STRELA": "res://shared/extra/models/m9m32m/m9m32m.glb",
	"IGLA": "res://shared/extra/models/m9m39/m9m39.glb",
	"9M331": "res://shared/extra/models/m9m331/m9m331.glb",
	"48N6E2": "res://shared/extra/models/m48n6e2/m48n6e2.glb",
	"SHAHED-136": "res://shared/extra/models/shahed136/shahed136.glb",
	"T-72": "res://shared/extra/models/t72/t72.glb",
	"EITAM": "res://shared/extra/models/eitam/eitam.glb",
	# The tankers (tanker.gd MODELS names the files too), listed here for the LODs and the compressed textures.
	"KC-46A": "res://shared/extra/models/tanker/kc46.glb",
	"RE'EM": "res://shared/extra/models/tanker/reem.glb",
	# The prologue's threats and Israel's batteries (modern-iaf/docs/campaign-plan.md §16.2, §16.9; docs/ai.md §27).
	"SHAHED-238": "res://shared/extra/models/shahed238/shahed238.glb",
	"PAVEH": "res://shared/extra/models/paveh/paveh.glb",
	# The Quds-1 is the Paveh, "visually identical" (Iran Watch): its model.
	"QUDS": "res://shared/extra/models/paveh/paveh.glb",
	"EMAD": "res://shared/extra/models/emad/emad.glb",
	"GHADR-1": "res://shared/extra/models/ghadr1/ghadr1.glb",
	"KHEIBAR SHEKAN": "res://shared/extra/models/kheibar_shekan/kheibar_shekan.glb",
	"TAMIR": "res://shared/extra/models/tamir/tamir.glb",
	"STUNNER": "res://shared/extra/models/stunner/stunner.glb",
	"ARROW 2": "res://shared/extra/models/arrow2/arrow2.glb",
	"ARROW 3": "res://shared/extra/models/arrow3/arrow3.glb",
	"IRON DOME LAUNCHER": "res://shared/extra/models/irondome_launcher/irondome_launcher.glb",
	"ARROW LAUNCHER": "res://shared/extra/models/arrow_launcher/arrow_launcher.glb",
	"DAVIDS SLING LAUNCHER": "res://shared/extra/models/davids_sling_launcher/davids_sling_launcher.glb",
	# The batteries' radars (docs/ai.md §27.6): Iron Dome's EL/M-2084 is the family's smaller one.
	"EL/M-2084 RADAR TAMIR": "res://shared/extra/models/mmr_iron_dome/mmr_iron_dome.glb",
	"EL/M-2084 RADAR": "res://shared/extra/models/mmr_davids_sling/mmr_davids_sling.glb",
	"GREEN PINE RADAR": "res://shared/extra/models/green_pine/green_pine.glb",
	# The weapons range's (its unit record target_barge names the file, as target_t72's).
	"TARGET BARGE": "res://shared/extra/models/target_barge/target_barge.glb",
	# The campaign's strike targets: their unit records name the files (modern-iaf/docs/campaign-plan.md §16.10).
	"EMAD TEL": "res://shared/extra/models/emad_tel/emad_tel.glb",
	"MATLA-UL-FAJR": "res://shared/extra/models/matla_ul_fajr/matla_ul_fajr.glb",
	"THAR-ALLAH HQ": "res://shared/extra/models/thar_allah_hq/thar_allah_hq.glb",
	"QODS PLANT": "res://shared/extra/models/qods_plant/qods_plant.glb",
	"HARDENED SHELTER": "res://shared/extra/models/hardened_shelter/hardened_shelter.glb",
	"AIR FORCE COMMAND": "res://shared/extra/models/af_command_hq/af_command_hq.glb",
	"KHOJIR PLANT": "res://shared/extra/models/khojir_plant/khojir_plant.glb",
	"ISFAHAN PLANT": "res://shared/extra/models/isfahan_plant/isfahan_plant.glb",
	# The weapons range's (tools/enemy_models/range.py; modern-iaf/docs/data-formats.md §4, §5.2).
	"F-16 HULK": "res://shared/extra/models/f16_hulk/f16_hulk.glb",
	"MIG-29 HULK": "res://shared/extra/models/mig29_hulk/mig29_hulk.glb",
	"STRAFE PANEL": "res://shared/extra/models/strafe_panel/strafe_panel.glb",
	"RANGE TYRE": "res://shared/extra/models/range_tyre/range_tyre.glb",
	"TARGET SLED": "res://shared/extra/models/target_sled/target_sled.glb",
	"TOW TRUCK": "res://shared/extra/models/tow_truck/tow_truck.glb",
	# Not units: the equipment at the aircraft (base_furniture.gd), the parachutes (terrain_view.gd _own_seat).
	"GROUND KIT": "res://shared/extra/models/ground_kit/ground_kit.glb",
	"PARACHUTE": "res://shared/extra/models/parachute/parachute.glb",
}


## The model path of the unit placed as `name` (UNITS); "" none.
static func unit_path(name: String) -> String:
	return UNITS.get(name, "")


const STORES := {
	"aim9_m.gltf": "aim9",
	"aim7_m.gltf": "aim7",
	"aim120_m.gltf": "aim120",
	"agm65_m.gltf": "agm65",
	"agm88_m.gltf": "agm88",
	"mk82_m.gltf": "mk82",
	"mk83_m.gltf": "mk83",
	"mk84_m.gltf": "mk84",
	"mk82lb_m.gltf": "mk82lb",
	"mk83lb_m.gltf": "mk83lb",
	"mk84lb_m.gltf": "mk84lb",
	"cbu87_m.gltf": "cbu87",
	"cbu93_m.gltf": "cbu87",
	"f16ftk_m.gltf": "f16ftk",
	"f16ftkm.gltf": "f16ftkm",
	"f16ftk600_m.gltf": "f16ftk600",
	"f16ftk300_m.gltf": "f16ftk300",
	"f15ftk610_m.gltf": "f15ftk610",
	"ecmpod_m.gltf": "ecmpod",
	"ell8222_m.gltf": "ell8222",
	"flrpod_m.gltf": "flrpod",
	"litening_m.gltf": "litening",
	"lantirn_m.gltf": "lantirn",
	"pathfinder_m.gltf": "pathfinder",
	"aim9x_m.gltf": "aim9x",
	"gbu31_m.gltf": "gbu31",
	"gbu31v3_m.gltf": "gbu31v3",
	"gbu38_m.gltf": "gbu38",
	"pyth5_m.gltf": "pyth5",
	"pyth4_m.gltf": "pyth4",
	"gbu32_m.gltf": "gbu32",
	"gbu39_m.gltf": "gbu39",
	"spice1000_m.gltf": "spice1000",
	"spice2000_m.gltf": "spice2000",
	"gbu28_m.gltf": "gbu28",
	"popeye_m.gltf": "popeye",
	"aa2_m.gltf": "aa2",
	"aa8_m.gltf": "aa8",
	"aa10_m.gltf": "aa10",
	"aa11_m.gltf": "aa11",
	"r73_m.gltf": "r73",
	"r27r_m.gltf": "r27r",
	"mig29ftk_m.gltf": "mig29ftk",
}
## Modern IAF's own in place of STORES': the 370 gal tank painted after photographs (tools/stores/store_paint.py).
const SIM_STORES := {"f16ftk_m.gltf": "f16ftk370"}

## The racks drawn over a station of four detailed stores (Models: Detailed; PlayerWeapons.attach_stores): the store's
## file -> the rack's detailed model (ours, tools/stores/ours.gd), stretched along its length to the four slots.
const RACKS := {"gbu39_m.gltf": "bru61"}
## Ours, Modern IAF: the racks of stores that have no original model to place them on a station (stores.gd
## rack_layout, a station with a rack weight): the store's file -> the rack's detailed model (tools/stores/ours.gd).
const OWN_RACKS := {"mk82_m.gltf": "ter9", "gbu38_m.gltf": "bru57"}


## The detailed store's model for the original file `f` (STORES, Modern IAF's SIM_STORES before it).
static func _store_path(f: String) -> String:
	var own: String = SIM_STORES.get(f, "") if SettingsBase.project_folder() == "modern-iaf" else ""
	return STORES_DIR + (own if own != "" else String(STORES[f])) + ".glb"


## The detailed model standing in for the original at `path` with the switch on (an F-16's: the Sufa with the F-16
## switch on Sufa, an F-15's: the F-15I with the F-15 switch on Ra'am, whatever Models says), else "".
static func detailed(path: String) -> String:
	var f := path.get_file()
	# Ours: the model of the aircraft definition the Extras switches pick (variant_model), when it exists.
	var own := variant_model(f)
	if own != "" and FileAccess.file_exists(SettingsBase.readable(own)):
		return own
	if String(_settings().get("models")) != "detailed":
		return ""
	var hd: String = DETAILED.get(f, _store_path(f) if STORES.has(f) else "")
	if hd != "" and not hd.begins_with("res://"):
		hd = _settings().converted(hd)
	return hd if hd != "" and FileAccess.file_exists(SettingsBase.readable(hd)) else ""


## Every detailed store's file (parse_ahead before the flight: a loadout can carry any).
static func detailed_stores() -> Array:
	var out := {}
	for f in STORES:
		out[_store_path(f)] = true
	return out.keys()


## The model an aircraft definition draws in place of the original model file `file` (IafAirframe.model_for: the
## F-16I Sufa's f16i.glb for f16_h.gltf on Sufa, docs/f16i.md §8; the F-15I Ra'am's f15i.glb, setup makes it under
## assets/, for f15_h.gltf on Ra'am, docs/aircraft-models.md §6.7; with Models on Original too, the 1998 game has
## neither), as a res:// or assets/ path; "" none.
static func variant_model(file: String) -> String:
	var s := _settings()
	var own: String = ClassDB.class_call_static("IafAirframe", "model_for", file, s.f16_variant, s.f15_variant)
	return own if own == "" or own.begins_with("res://") else s.converted(own)


## The aircraft definitions' models (IafAirframe.models), read by Settings at start-up (read_airframe_models) for
## is_detailed on workers. Not in this static's initializer: that runs on whichever thread loads the script first, the
## flight scene's loader thread (terrain_preload.gd), where gdext refuses the call (a panic, the list left empty and
## six instances leaked at exit).
static var _airframe_models := PackedStringArray()


## Fills _airframe_models: on the main thread (Settings._ready).
static func read_airframe_models() -> void:
	if ClassDB.class_exists("IafAirframe"):
		_airframe_models = ClassDB.class_call_static("IafAirframe", "models")


## True for our detailed models (DETAILED, STORES, UNITS, the aircraft definitions' models in the repo): parsed with
## LODs. By the path alone (the parse runs on workers).
static func is_detailed(path: String) -> bool:
	return (
		DETAILED.values().has(path)
		or path in _airframe_models
		or path.begins_with(STORES_DIR)
		or _made_by_setup(path)
		or UNITS.values().has(path)
	)


## A detailed model setup made under assets/ (DETAILED's paths without res://, and Modern IAF's Ra'am in its plane
## folder, crates/iaf-tools/src/raam.rs): its textures are compressed at the parse, as the stores'.
static func _made_by_setup(path: String) -> bool:
	return path.contains("/converted/models/") or path.contains("/converted/own/planes/")


## A new scene of a model opened with open(), with Model detail when it is on (util/model_detail.gd). A detailed
## model's closed gear doors (LdgDrUp) start hidden: a static model stands on its gear (AircraftModel shows them once
## the gear is up).
static func instance(model: Array) -> Node3D:
	var n := model[0].generate_scene(model[1]) as Node3D
	for gm: GLTFMesh in model[1].get_meshes():  # each made mesh knows its parse's arrays (surface_arrays)
		var am = gm.mesh.get_mesh()
		if am != null and not am.has_meta(IMPORTED):
			am.set_meta(IMPORTED, weakref(gm.mesh))  # weak: the ImporterMesh holds its mesh
	ModelDetail.apply(n, String(model[1].get_meta("path", "")))
	var up := n.find_child("LdgDrUp", true, false)
	if up != null:
		up.visible = false
	return n


## A model's made mesh: its parse's ImporterMesh (instance; a weak reference), whose arrays stay in memory while the
## parse does (model()).
const IMPORTED := "imported"


## Surface `s` of `mesh` as arrays (Mesh.surface_get_arrays): a model's from its parse in memory, else read back from
## the GPU (each read waits for the GPU's frame: the flight's loading read its jet's model so for 0.1–0.3 s a time).
## The caller's own to change: the parse's arrays serve every later flight. The deep duplicate shares each packed
## array's data until it is written, so a caller that only reads copies no vertices.
static func surface_arrays(mesh: Mesh, s: int) -> Array:
	var im = mesh.get_meta(IMPORTED).get_ref() if mesh.has_meta(IMPORTED) else null
	return im.get_surface_arrays(s).duplicate(true) if im is ImporterMesh else mesh.surface_get_arrays(s)


## Where model_aabb() measures each mesh: its own frame (no transform), the model node's frame, the world.
enum { MESH_SPACE, NODE_SPACE, GLOBAL_SPACE }


## The merged bounds of every mesh under `node`, each in `space` (the mesh's own frame when the node is
## outside the tree), but Modern IAF's afterburner flames; AABB() when it has none.
static func model_aabb(node: Node3D, space := NODE_SPACE) -> AABB:
	var inv := (
		node.global_transform.affine_inverse()
		if space == NODE_SPACE and node.is_inside_tree()
		else Transform3D.IDENTITY
	)
	var box := AABB()
	var first := true
	for mi: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null or mi.has_meta("plume"):
			continue
		var b := (
			mi.get_aabb()
			if space == MESH_SPACE or not node.is_inside_tree()
			else (inv * mi.global_transform) * mi.get_aabb()
		)
		box = b if first else box.merge(b)
		first = false
	return box
