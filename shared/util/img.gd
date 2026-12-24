# Small image, font and screenshot helpers shared by the menus, the cockpit and the tools.
extends RefCounted

## The Settings autoload's script, for its statics: tests preload this before the autoloads exist.
const SettingsBase := preload("res://shared/settings.gd")


## A soft white dot fading to clear at its rim: Modern IAF's stand-in for the original effects sprites
## (Settings.original_art()).
static func soft_dot() -> Texture2D:
	var g := Gradient.new()
	g.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0)])
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(0.5, 0.0)
	return t


## `img` compressed to S3TC in place, as Image.compress(Image.COMPRESS_S3TC). An exported game (a release bundle,
## docs/release.md) has no encoder behind Image.compress: there an opaque image becomes BC1 by IafImage.bc1 (the
## texpresso encoder setup's .dds use), and an image with alpha stays uncompressed. The extension is callable from the
## main thread only, so on a worker thread the image is only marked (meta "s3tc") and its caller compresses it again
## on the main thread (terrain.gd _finish_jobs, gltf.gd open). A `normal` map becomes RGTC (BC5, its two channels)
## where the encoder is there, BC1 in a release bundle.
static func compress_s3tc(img: Image, normal := false) -> void:
	if img.is_compressed():  # a file's own blocks (the F-16's seat sheet, BC7)
		return
	if not OS.has_feature("template"):
		img.compress(Image.COMPRESS_S3TC, Image.COMPRESS_SOURCE_NORMAL if normal else Image.COMPRESS_SOURCE_GENERIC)
		return
	if img.detect_alpha() != Image.ALPHA_NONE:
		return
	if OS.get_thread_caller_id() != OS.get_main_thread_id():
		img.set_meta("s3tc", true)
		return
	img.remove_meta("s3tc")
	var mips := img.has_mipmaps()
	img.convert(Image.FORMAT_RGBA8)
	var w := img.get_width()
	var h := img.get_height()
	var bc1: PackedByteArray = ClassDB.class_call_static("IafImage", "bc1", img.get_data(), w, h, mips)
	img.set_data(w, h, mips, Image.FORMAT_DXT1, bc1)


## An image file as a texture (with mipmaps when asked); null when the file is missing.
static func load_texture(path: String, mipmaps := false) -> ImageTexture:
	var img := _take(path, mipmaps)
	if img == null:
		img = _decode(path, mipmaps)
	return ImageTexture.create_from_image(img) if img != null else null


## An image file as an Image (prefetch()'s when asked for); null when the file is missing.
static func load_image(path: String, mipmaps := false) -> Image:
	var img := _take(path, mipmaps)
	return img if img != null else _decode(path, mipmaps)


## Images decoded ahead on worker threads (prefetch): "path|mipmaps" -> task id, then -> the Image. load_texture()
## takes each as often as it was asked for (the flight's loading screen and cockpit art, decoded while the mission
## screens are open; the F-35I's cockpit and the scene's default F-16 cockpit share the MFD and RWR art).
static var _tasks := {}
static var _ready := {}
static var _wants := {}
static var _lock := Mutex.new()


## Starts decoding `path` (with its mipmaps) on a worker thread for `uses` later load_texture() calls (once per file;
## asking again keeps the larger count).
static func prefetch(path: String, mipmaps := false, uses := 1) -> void:
	var key := "%s|%s" % [path, mipmaps]
	_wants[key] = maxi(int(_wants.get(key, 0)), uses)
	if not _tasks.has(key):
		_tasks[key] = WorkerThreadPool.add_task(_prefetch_task.bind(path, mipmaps, key), false, "image prefetch")


## True while a prefetch() still decodes.
static func prefetching() -> bool:
	return _tasks.values().any(func(t): return t >= 0 and not WorkerThreadPool.is_task_completed(t))


## Waits for the prefetches nobody took and drops their images. At exit (Settings, see Gltf.finish_ahead).
static func finish_prefetch() -> void:
	for t in _tasks.values():
		if t >= 0:
			WorkerThreadPool.wait_for_task_completion(t)
	_tasks.clear()
	_wants.clear()
	_lock.lock()
	_ready.clear()
	_lock.unlock()


static func _prefetch_task(path: String, mipmaps: bool, key: String) -> void:
	var img := _decode(path, mipmaps)
	_lock.lock()
	_ready[key] = img
	_lock.unlock()


static func _decode(path: String, mipmaps: bool) -> Image:
	path = SettingsBase.readable(path)
	var img := Image.load_from_file(path) if FileAccess.file_exists(path) else null
	if img != null and mipmaps:
		img.generate_mipmaps()
	return img


## prefetch()'s Image (waiting for it if still decoding), null when none was asked for.
static func _take(path: String, mipmaps: bool) -> Image:
	var key := "%s|%s" % [path, mipmaps]
	if not _tasks.has(key):
		return null
	if _tasks[key] >= 0:
		WorkerThreadPool.wait_for_task_completion(_tasks[key])
		_tasks[key] = -1  # waited for: a task is waited for once
	_lock.lock()
	var img: Image = _ready.get(key)
	_wants[key] -= 1
	if _wants[key] <= 0:
		_tasks.erase(key)
		_ready.erase(key)
		_wants.erase(key)
	_lock.unlock()
	return img


## The original's masked sprites: the top half is the sprite, the bottom half its AND mask
## (black = sprite). Returns the sprite as RGBA with the mask as alpha.
static func masked_sprite(img: Image) -> Image:
	if img.is_compressed():
		img.decompress()
	var h := img.get_height() / 2
	var out := Image.create(img.get_width(), h, false, Image.FORMAT_RGBA8)
	for y in h:
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			c.a = 1.0 - img.get_pixel(x, y + h).get_luminance()
			out.set_pixel(x, y, c)
	return out


## A Windows .cur (the menu's 32×32 monochrome cursors) as [RGBA Image, hotspot]; [] when unreadable.
## AND 0 / XOR 0 = black, 0 / 1 = white, 1 / 0 = transparent, 1 / 1 (screen invert) = black.
static func load_cursor(path: String) -> Array:
	if not FileAccess.file_exists(path):
		return []
	var d := FileAccess.get_file_as_bytes(path)
	if d.size() < 22 + 40 or d.decode_u16(2) != 2:
		return []
	var hot := Vector2(d.decode_u16(10), d.decode_u16(12))
	var off := d.decode_u32(18)
	var w := d.decode_s32(off + 4)
	var h := d.decode_s32(off + 8) / 2
	if d.decode_u16(off + 14) != 1 or w <= 0 or h <= 0:
		return []
	var stride := ((w + 31) / 32) * 4
	var xor_at := off + d.decode_u32(off) + 8  # after the header and the 2-colour palette
	var and_at := xor_at + stride * h
	if and_at + stride * h > d.size():
		return []
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in h:
		var row := h - 1 - y  # bottom-up
		for x in w:
			var bit := 7 - x % 8
			var a := (d[and_at + row * stride + x / 8] >> bit) & 1
			var c := (d[xor_at + row * stride + x / 8] >> bit) & 1
			img.set_pixel(
				x, y, Color(0, 0, 0, 0) if a == 1 and c == 0 else (Color.WHITE if a == 0 and c == 1 else Color.BLACK)
			)
	return [img, hot]


## Arial, the original's text font (docs/front-end.md §4); Liberation Sans is metric-compatible.
static func arial(weight := 400, italic := false) -> SystemFont:
	var f := SystemFont.new()
	f.font_names = PackedStringArray(["Arial", "Liberation Sans"])
	f.font_weight = weight
	f.font_italic = italic
	return f


## `--screenshot` runs: after `frames` more frames, saves what `node`'s viewport shows as a PNG and quits.
static func screenshot_and_quit(node: Node, path: String, frames := 0) -> void:
	for i in frames:
		await node.get_tree().process_frame
	node.get_viewport().get_texture().get_image().save_png(path)
	node.get_tree().quit()
