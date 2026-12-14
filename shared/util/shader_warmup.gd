# The first start's shader compiles, moved into the front end (docs/rendering.md §1.6 "The first start"): while the
# menus show, the materials a flight draws (shared/util/flight_materials.tres, recorded by
# tests/godot/_flight_materials.gd) are made and put in the world once, unseen (far below the ground), so Godot
# compiles their shaders and pipelines on its worker threads and keeps them in its caches; the flight's own materials
# then find them there. The list loads on a loader thread once the menus have settled (a first start's menus make
# their own shaders in their first seconds); Godot finishes the load on the main thread in one frame.
# Godot compiles a mesh's pipelines in the background only while some 3D view draws, and only for the passes and the
# sample count (RenderOptions.PIPELINE_MSAA) used so far: a 16-pixel view (_view, nothing in it) draws with the
# flight's anti-aliasing. With TAA or the temporal upscaler its first frame switches on the motion-vector shaders,
# which start compiling for every shader made by then; a material made after that, or a quad whose shader is still
# compiling, makes the menu frame wait. So: every material is made first (one per quick frame, get_rid), then the view,
# then COMPILED ms later the quads, one at a time; then COMPILED ms of the 3D cockpit's 4x sample count
# (_cockpit_samples). Freed when the flight's loading is done. The front ends call poll() every frame
# (TerrainPreload.follow). Nothing in the headless runs.
extends RefCounted

## Loaded when used (they name the Settings autoload, which a test's preload of this script runs before).
const RENDER_OPTIONS := "res://shared/terrain/render_options.gd"
const CLOUDS := "res://shared/terrain/volumetric_clouds.gd"

## In the .pck: the bundles' export bakes its materials' shaders (docs/release.md "Baked shaders").
const PATH := "res://shared/util/flight_materials.tres"
## Far below the ground: no view ever has them in its frustum.
const HIDE_AT := Vector3(0.0, -100000.0, 0.0)
## A quick menu frame, in seconds; the quick frames in a row before the list's load starts (2 s at 60 Hz: the first
## mission page's own shaders are made by then) and before each material.
const QUICK := 0.05
const SETTLED := 120
const BETWEEN := 3
## ms from the view's first frame to the first quad: the motion-vector shaders it switched on compile meanwhile on the
## worker threads (≈ 17 s on the Iris Xe laptop, cold), so a quad's first frame finds them made.
const COMPILED := 30000

enum { IDLE, LOADING, DONE }
static var _state := IDLE
static var _node: Node3D = null
static var _pending: Array = []
static var _unmade: Array = []  # the materials not made yet (all of _pending until the view comes)
static var _quick := 0
static var _quad: QuadMesh = null
static var _view: SubViewport = null
static var _view_at := 0  # ms: when the view came
static var _cockpit_at := 0  # ms: when the 3D cockpit's sample count went in (-1: done)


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
			(_unmade.pop_front() as Material).get_rid()  # its shader, compiled on the worker threads
	elif _node != null and _view == null:
		_view = _make_view()
		tree.root.add_child(_view)
		_view_at = Time.get_ticks_msec()
		load(CLOUDS).prepare()
	elif (
		_node != null and not _pending.is_empty() and _quick >= BETWEEN and Time.get_ticks_msec() - _view_at > COMPILED
	):
		_quick = 0
		_add(_node, _pending.pop_front())
	elif _node != null and _pending.is_empty() and _cockpit_at == 0:
		_cockpit_samples()
	elif _cockpit_at > 0 and Time.get_ticks_msec() - _cockpit_at > COMPILED:
		load(RENDER_OPTIONS).sync_pipeline_samples()
		_cockpit_at = -1
	if _state == IDLE and _quick >= SETTLED:
		_state = DONE
		if DisplayServer.get_name() != "headless" and ResourceLoader.exists(PATH):
			ResourceLoader.load_threaded_request(PATH, "", true)
			_state = LOADING
	if _state != LOADING or ResourceLoader.load_threaded_get_status(PATH) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		return
	_state = DONE
	var res: Resource = ResourceLoader.load_threaded_get(PATH)
	if res != null:
		_pending = res.get_meta("materials", []).duplicate()
		_unmade = _pending.duplicate()
		_node = _instances([])
		_node.set_meta("materials", _pending.duplicate())  # the sky's and the canvas items' too (they have no node)
		tree.root.add_child(_node)
		print("shader warm-up: %d materials" % _pending.size())


## Waits for the list's load still running (at exit: no loader task left behind, Gltf.finish_ahead says why) and ends
## the warm-up (a flight started before the menus settled has no warm-up after it).
static func finish() -> void:
	if _state == LOADING:
		ResourceLoader.load_threaded_get(PATH)
	_state = DONE
	_pending.clear()
	_unmade.clear()


## Frees the warm-up's nodes (the flight's loading is done: the flight's own materials hold the shaders now).
static func stop() -> void:
	finish()
	if _node != null:
		_node.queue_free()
		_node = null
	if _view != null:
		_view.queue_free()
		_view = null


## The 3D cockpit draws with MSAA 4× whatever the flight's anti-aliasing (cockpit_origin.gd), and Godot compiles a
## mesh's pipelines for one sample count, PIPELINE_MSAA's: when the flight's is another, the quads' pipelines compile
## again for 4× (every surface's, in the background) for COMPILED ms, so the cockpit's first frame finds its shaders'
## 4× variants made (in the drivers' caches: its meshes are not the quads').
static func _cockpit_samples() -> void:
	var ro: GDScript = load(RENDER_OPTIONS)
	_cockpit_at = -1
	if ro.msaa() != Viewport.MSAA_4X:
		ProjectSettings.set_setting(ro.PIPELINE_MSAA, Viewport.MSAA_4X)
		_cockpit_at = Time.get_ticks_msec()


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
