# The first start's shader compiles, moved into the front end (docs/rendering.md §1.6 "The first start"): while the
# menus show, the materials a flight draws (shared/util/flight_materials/, one file each, recorded by
# tests/godot/_flight_materials.gd) are made and put in the world once, unseen (far below the ground), so Godot
# compiles their shaders and pipelines on its worker threads and keeps them in its caches; the flight's own materials
# then find them there. The list loads on a loader thread once the menus have settled (a first start's menus make
# their own shaders in their first seconds), one file at a time: Godot makes a loaded shader on the main thread, in
# the frame after its load, so one file's shader per frame.
# Godot compiles a mesh's pipelines in the background only while some 3D view draws, and only for the passes and the
# sample count (RenderOptions.PIPELINE_MSAA) used so far: a 16-pixel view (_view, nothing in it) draws with the
# flight's anti-aliasing. With TAA or the temporal upscaler its first frame switches on the motion-vector shaders,
# which start compiling for every shader made by then; a material made after that, or a quad whose shader is still
# compiling, makes the menu frame wait. So: every material's shader compiles first (one per quick frame,
# compile_ahead) and the materials are made once those are done (settled), then the view and its variants (settled),
# then the 3D cockpit's materials at its 4x sample count (_cockpit_samples), then every material's quad at the flight's
# sample count, one at a time; then the quads go. Each step waits for the worker threads to have taken the compiles of
# the one before (_busy): those run at high priority, in order, and a flight started meanwhile waits behind all those
# still queued. The materials are freed when the flight's loading is done. The front ends call poll() every frame
# (TerrainPreload.follow). Nothing in the headless runs.
extends RefCounted

## Loaded when used (they name the Settings autoload, which a test's preload of this script runs before).
const RENDER_OPTIONS := "res://shared/terrain/render_options.gd"
const CLOUDS := "res://shared/terrain/volumetric_clouds.gd"

## In the .pck: the bundles' export bakes its materials' shaders (docs/release.md "Baked shaders"). One material per
## file, 000.tres, 001.tres… (file(i)).
const DIR := "res://shared/util/flight_materials"
## Far below the ground: no view ever has them in its frustum.
const HIDE_AT := Vector3(0.0, -100000.0, 0.0)
## A quick menu frame, in seconds; the quick frames in a row before the list's load starts (2 s at 60 Hz: the first
## mission page's own shaders are made by then) and before each material.
const QUICK := 0.05
const SETTLED := 120
const BETWEEN := 3
## A material of the 3D cockpit, drawn with MSAA 4× (_cockpit_samples).
const MSAA_4X := "msaa_4x"

enum { IDLE, LOADING, DONE }
static var _state := IDLE
static var _node: Node3D = null
static var _pending: Array = []
static var _unmade: Array = []  # the list's materials not made yet
static var _quick := 0
static var _quad: QuadMesh = null
static var _view: SubViewport = null
static var _four := 0  # 0 before the 3D cockpit's 4x pass (_cockpit_samples), 1 in it, 2 the flight's, -1 done
static var _drain := -1  # a task queued after the compiles started so far (_busy)
static var _drain_due := false  # a step done: its compiles are queued by the frame drawn after it
static var _file := 0  # the list's file loading (LOADING)
static var _over := false  # done in this run, or cut short by a flight (which made its own shaders)
static var _made: Array = []  # materials whose shaders compile (_twins), not used yet
static var _twins: Array = []
static var _seen := {}  # settled()'s, for the step under way
static var _settling := true
static var _asked := false  # ready() read WARM_FILE
static var _marks: Array[int] = []  # settled()'s tasks under way
static var _marks_lock := Mutex.new()

## Written when a warm-up is done, in Godot's own shader cache folder (cleared with it): what the compiled shaders fit
## (_key).
const WARM_FILE := "user://shader_cache/warm-up.txt"

const SETTLE_MS := 180000

static var _strokes: Node2D = null  # _draw_strokes()'s

## Shaders by their code (shader()): the list's own, registered as they load, and every shader made by shader().
static var _by_code := {}
static var _code_lock := Mutex.new()


## A shader of `code`, for the shaders the flight makes from code: the one made before with the same code when there
## is one (the list's, made and compiled in the menus with its motion-vector variants), else a new one, kept for the
## next caller. A shader made while a TAA view draws holds that frame until Godot has compiled it (the flight's
## effects step waited 2.4–5.1 s for its particles' and sprites' shaders, cold, Iris Xe laptop); one shared is
## compiled once. Any thread (the models' parse makes Model detail's).
static func shader(code: String) -> Shader:
	_code_lock.lock()
	var sh: Shader = _by_code.get(code)
	if sh == null:
		sh = Shader.new()
		sh.code = code
		_by_code[code] = sh
	_code_lock.unlock()
	return sh


## The list's material `m`'s shaders (its next passes' too) for shader().
static func _share(m: Material) -> void:
	while m != null:
		if m is ShaderMaterial and m.shader != null:
			_code_lock.lock()
			if not _by_code.has(m.shader.code):
				_by_code[m.shader.code] = m.shader
			_code_lock.unlock()
		m = m.next_pass


## The list's file `i`.
static func file(i: int) -> String:
	return DIR.path_join("%03d.tres" % i)


## The list's materials, loaded at once (the recorder, the tests).
static func materials() -> Array:
	var a := []
	var i := 0
	while ResourceLoader.exists(file(i)):
		a.append(load(file(i)))
		i += 1
	return a


## Starts the list's load on a loader thread once the menus have settled; when it is loaded, makes its materials, one
## per quick frame, then the view, then puts the materials in the world, one per call after BETWEEN quick frames.
## `delta`: the frame's time, the tree's when negative (a test passes its own, so a busy machine's slow frames do not
## hold the warm-up back).
static func poll(tree: SceneTree, delta := -1.0) -> void:
	if delta < 0.0:
		delta = tree.root.get_process_delta_time()
	_quick = _quick + 1 if delta < QUICK else 0
	if _view != null:
		_set_aa(_view)  # a change in the Preferences meanwhile
	if not _unmade.is_empty():
		if _quick > 0:
			_ran("warm-up material, %d left" % (_unmade.size() - 1))
			_made.append(_unmade.pop_front())
			_twins.append_array(compile_ahead(_made[-1]))
	elif not _made.is_empty():
		if _twins.is_empty() or settled(_seen):
			_twins.clear()  # the material takes its shader over below, compiled
			_ran("warm-up material made")
			(_made.pop_front() as Material).get_rid()
	elif _node != null and _view == null:
		_ran("warm-up view")
		_view = _make_view()
		tree.root.add_child(_view)
		load(CLOUDS).prepare()
		_seen = {}
	elif _node != null and _settling:
		_settling = not settled(_seen)  # the motion-vector variants of every shader
	elif _node != null and not _busy():
		if _four == 0:
			_ran("warm-up 4x samples")
			_cockpit_samples()
		elif not _pending.is_empty():
			if _quick >= BETWEEN:
				_quick = 0
				_ran("warm-up quad, %d left" % (_pending.size() - 1))
				_add(_node, _pending.pop_front())
				_drain_due = true
		elif _four == 1:  # the 3D cockpit's done: every material at the flight's sample count
			_ran("warm-up flight samples")
			_clear()
			_four = 2
			load(RENDER_OPTIONS).sync_pipeline_samples()
			_pending = _node.get_meta("materials").duplicate()
		elif _four == 2:
			_ran("warm-up end")
			_clear()
			_four = -1
			_over = true
			DirAccess.make_dir_recursive_absolute(WARM_FILE.get_base_dir())
			var f := FileAccess.open(WARM_FILE, FileAccess.WRITE)
			if f != null:
				f.store_string(_key())
	if _strokes != null and _node != null:
		_strokes.queue_free()
		_strokes = null
	if _state == IDLE and _quick >= SETTLED:
		_state = DONE
		if DisplayServer.get_name() != "headless" and ResourceLoader.exists(file(0)):
			ResourceLoader.load_threaded_request(file(0))
			_file = 0
			_state = LOADING
			_strokes = _draw_strokes()
			tree.root.add_child(_strokes)
		else:
			_over = true
	if (
		_state != LOADING
		or _quick == 0
		or ResourceLoader.load_threaded_get_status(file(_file)) == ResourceLoader.THREAD_LOAD_IN_PROGRESS
	):
		return
	_ran("warm-up load %d" % _file)
	var m = ResourceLoader.load_threaded_get(file(_file))
	if m is Material:
		_pending.append(m)
		_share(m)
	_file += 1
	if ResourceLoader.exists(file(_file)):
		ResourceLoader.load_threaded_request(file(_file))
		return
	_state = DONE
	_unmade = _pending.duplicate()
	_pending = []
	_node = _instances([])
	_node.set_meta("materials", _unmade.duplicate())  # the sky's and the canvas items' too (they have no node)
	tree.root.add_child(_node)
	print("shader warm-up: %d materials" % _unmade.size())


## The kinds of 2D drawing the first pages have not used (the briefing map's fills, lines and smooth lines), drawn clear
## before the warm-up's queue: a mission page first opened behind it waited 13 s in one frame for their pipelines.
static func _draw_strokes() -> Node2D:
	var n := Node2D.new()
	n.name = "ShaderWarmUpStrokes"
	n.draw.connect(
		func():
			var c := Color(1, 1, 1, 0)
			var tri := PackedVector2Array([Vector2.ZERO, Vector2(2, 0), Vector2(0, 2)])
			n.draw_colored_polygon(tri, c)
			n.draw_polyline(tri, c)
			n.draw_polyline(tri, c, 2.0, true)
			n.draw_multiline(PackedVector2Array([Vector2.ZERO, Vector2(2, 2)]), c)
			n.draw_line(Vector2.ZERO, Vector2(2, 2), c)
			n.draw_line(Vector2.ZERO, Vector2(2, 2), c, 2.0, true)
			n.draw_circle(Vector2.ONE, 1.0, c)
			n.draw_circle(Vector2.ONE, 1.0, c, false, 1.0, true)
	)
	return n


## The step for this frame's stall line (Settings.ran; the autoload by node, as RENDER_OPTIONS is loaded when used).
static func _ran(what: String) -> void:
	Engine.get_main_loop().root.get_node("Settings").ran(what)


## Waits for the list's load still running (at exit: no loader task left behind, Gltf.finish_ahead says why) and ends
## the warm-up (a flight started before the menus settled has no warm-up after it).
static func finish() -> void:
	if _state == LOADING:
		ResourceLoader.load_threaded_get(file(_file))
	_state = DONE
	_over = true
	for id in _marks:
		WorkerThreadPool.wait_for_task_completion(id)
	_marks.clear()
	_pending.clear()
	_unmade.clear()
	_made.clear()
	_twins.clear()
	if _drain >= 0:
		WorkerThreadPool.wait_for_task_completion(_drain)
		_drain = -1
	_drain_due = false


## Frees the warm-up's nodes (the flight's loading is done: the flight's own materials hold the shaders now).
static func stop() -> void:
	finish()
	if _node != null:
		_node.queue_free()
		_node = null
	if _view != null:
		_view.queue_free()
		_view = null
	if _strokes != null:
		_strokes.queue_free()
		_strokes = null


## Whether a 3D view in the menus finds its shaders in Godot's caches: the warm-up is over, or an earlier run finished
## one for the same Godot, GPU driver, anti-aliasing and list. A jet made before that waits for the warm-up's queue:
## a pick in the Hangar held one frame for 13-28 s (docs/rendering.md section 1.6 "The Hangar's jet").
static func ready() -> bool:
	if not _over and not _asked:
		_asked = true
		_over = FileAccess.file_exists(WARM_FILE) and FileAccess.get_file_as_string(WARM_FILE) == _key()
	return _over


## Whether its compiles are queued or run: a quit then waits for them (Godot ends every compile it queued).
static func under_way() -> bool:
	return _node != null and not _over


static func _key() -> String:
	var ro: GDScript = load(RENDER_OPTIONS)
	var n := 0
	while ResourceLoader.exists(file(n)):
		n += 1
	return str(
		[
			Engine.get_version_info().hash,
			RenderingServer.get_video_adapter_name(),
			OS.get_video_adapter_driver_info(),
			OS.get_version(),
			ro.msaa(),
			ro.motion_vectors(),
			n
		]
	)


## Starts compiling `m`'s shader (and its next passes') on the worker threads without a wait: Godot makes the frame that
## first uses a material wait for its shader, 0.1-0.4 s each, cold. A twin shares the shader, and with no shader set on
## the twin nothing waits. Keep the twins returned until settled(), then use `m`.
static func compile_ahead(m: Material) -> Array:
	var twins := []
	while m != null:
		var twin: Material = m.duplicate()
		twin.next_pass = null
		RenderingServer.material_set_shader(twin.get_rid(), RID())
		twins.append(twin)
		m = m.next_pass
	return twins


## True once every compile Godot had queued when `seen` (the caller's, empty at first) was new is finished: call it
## every frame. Godot tells no script when a compile ends, so each worker thread is watched for coming free: the queue
## runs in order, so a thread that runs a mark has ended what it took before it. After SETTLE_MS it gives up waiting (a
## thread held by a long task, a pool of fewer threads than processors): what comes next may then hold its frame.
static func settled(seen: Dictionary) -> bool:
	var now := Time.get_ticks_msec()
	_marks_lock.lock()
	var late: bool = now - seen.get_or_add("since", now) > SETTLE_MS
	var free := seen.size() > OS.get_processor_count()  # "since" and every thread
	_marks_lock.unlock()
	if free or late:
		if late and not free:
			print("shader compiles: not settled after %d s, going on" % (SETTLE_MS / 1000))
		return true
	if _marks.any(func(id): return not WorkerThreadPool.is_task_completed(id)):
		return false
	for id in _marks:
		WorkerThreadPool.wait_for_task_completion(id)
	_marks.clear()
	for i in OS.get_processor_count():
		_marks.append(WorkerThreadPool.add_task(_mark.bind(seen), true, "compiles settled"))
	return false


## A mark: long enough that no one thread runs them all.
static func _mark(seen: Dictionary) -> void:
	OS.delay_usec(500)
	_marks_lock.lock()
	seen[OS.get_thread_caller_id()] = true
	_marks_lock.unlock()


## True while the worker threads have not yet taken the compiles of the last step: a task queued after them (the
## frame after the step, which queued them) has not run.
static func _busy() -> bool:
	if _drain >= 0:
		if not WorkerThreadPool.is_task_completed(_drain):
			return true
		WorkerThreadPool.wait_for_task_completion(_drain)
		_drain = -1
	if _drain_due:
		_drain_due = false
		_drain = WorkerThreadPool.add_task(func(): pass, true, "shader warm-up step")
		return true
	return false


## True while the 3D cockpit's materials are drawn at 4× (_cockpit_samples): PIPELINE_MSAA is the warm-up's then.
static func holds_samples() -> bool:
	return _four == 1 and _node != null


## The 3D cockpit draws with MSAA 4× whatever the flight's anti-aliasing (cockpit_origin.gd), and Godot compiles a
## mesh's pipelines for one sample count, PIPELINE_MSAA's: when the flight's is another, PIPELINE_MSAA goes to 4× and
## the 3D cockpit's materials (the recorder marks them MSAA_4X) get their quads first, one at a time, so the cockpit's
## first frame finds its shaders' 4× variants made (in the drivers' caches: its meshes are not the quads'; its frame
## took 6–12 s cold without them, the longest of the loading). Then they go, PIPELINE_MSAA is the flight's again and
## every material gets its quad. A change of PIPELINE_MSAA compiles every quad in the world again, so none is in then;
## at the end the quads go too (left in, the flight's own change of the draw state compiled them all again).
static func _cockpit_samples() -> void:
	var ro: GDScript = load(RENDER_OPTIONS)
	_four = 1
	_pending = []
	if ro.msaa() != Viewport.MSAA_4X:
		ProjectSettings.set_setting(ro.PIPELINE_MSAA, Viewport.MSAA_4X)
		_pending = _node.get_meta("materials").filter(func(m): return m.has_meta(MSAA_4X))


## The quads and emitters out of the world (their materials stay, the node's meta).
static func _clear() -> void:
	for c in _node.get_children():
		c.free()


## The view the warm-up draws: the flight's sample count (also PIPELINE_MSAA's) and TAA when the flight draws motion
## vectors, a camera and nothing to see.
static func _make_view() -> SubViewport:
	var ro: GDScript = load(RENDER_OPTIONS)
	ro.sync_pipeline_samples()
	var v := SubViewport.new()
	v.name = "ShaderWarmUpView"
	v.size = Vector2i(16, 16)
	v.own_world_3d = true
	_set_aa(v)
	v.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	v.add_child(Camera3D.new())
	return v


## The flight's anti-aliasing on the view `v`, each value set only when it differs (a change rebuilds its buffers).
static func _set_aa(v: SubViewport) -> void:
	var ro: GDScript = load(RENDER_OPTIONS)
	if v.msaa_3d != ro.msaa():
		v.msaa_3d = ro.msaa()
	if v.use_taa != ro.motion_vectors():
		v.use_taa = ro.motion_vectors()


## A node with one tiny quad per spatial material (the shader and its pipelines; casting shadows, as the flight's, so
## their shadow pipelines too) and a stopped particle emitter per process material (the sky's and the canvas items'
## shaders compile as they are made).
static func _instances(materials: Array) -> Node3D:
	var n := Node3D.new()
	n.name = "ShaderWarmUp"
	n.position = HIDE_AT
	for m in materials:
		_add(n, m)
	return n


## Adds the material's quad or emitter to the warm-up's node `n` (none for a sky or canvas item material).
static func _add(n: Node3D, m: Material) -> void:
	if _quad == null:
		_quad = QuadMesh.new()
		_quad.size = Vector2(0.001, 0.001)
	var quad := _quad
	if m is ParticleProcessMaterial:
		var p := GPUParticles3D.new()
		p.process_material = m
		p.emitting = false
		p.draw_pass_1 = quad
		n.add_child(p)
	elif m is BaseMaterial3D or m is ShaderMaterial and m.shader.get_mode() == Shader.MODE_SPATIAL:
		var mi := MeshInstance3D.new()
		mi.mesh = quad
		mi.material_override = m
		n.add_child(mi)
