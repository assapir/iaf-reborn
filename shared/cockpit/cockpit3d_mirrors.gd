# Ours: the canopy bow's mirrors of a 3D cockpit (the F-15I's; docs/f15i.md §4.1), a child of cockpit3d.gd. The shader
# (bow_mirror.gdshader) works out each pixel's reflected ray, so the horizon turns with the jet and moves with the
# pilot's head; this script gives it what the ray meets:
#   - the jet aft of the mirrors, a picture by a camera at the middle mirror, retaken every JET_S and as the
#     sun moves round the jet in a turn or a roll;
#   - the ground: the coarse photo of the theatre around the jet, the jet's height over it, the sun's light, the haze.
extends Node

const TerrainNode := preload("res://shared/terrain/terrain.gd")

const JET_S := 5.0
## Sooner, once the sun's direction in the jet's frame has moved SUN_COS (the cosine of 10 deg), TURN_S apart at least.
const TURN_S := 0.5
const SUN_COS := 0.985
const JET_PX := Vector2i(1536, 576)
const JET_FOV := 100.0  # deg across
## The visual layer the jet's picture is taken on: only the cockpit-view model's in the cockpit's own world
## (cockpit_origin.gd). In the flight's world the bit is night_lights.gd LAYER: no jet picture there (_own_world).
const LAYER := 1 << 18
## The photo's node: this level where the theatre has it (Israel's: the whole theatre, 512 m a texel), else its root.
const PHOTO_LEVEL := 9
## The photo is chosen under a point this far (m) aft, where the mirrors look.
const AFT_M := 20000.0

var _tv: Node3D
var _glass: MeshInstance3D
var _mat := ShaderMaterial.new()
var _middle := Vector3.ZERO  # the middle mirror's centre, in the mesh
## Made in _ready: a model without the mirrors' glass is given up before it (setup), and would leave them orphans.
var _view: SubViewport
var _camera: Camera3D
var _t := 0.0
var _sun_at := Vector3.ZERO  # the sun's direction in the jet's frame in the picture
var _photo := []  # [the terrain tree, the node] in the shader
var _next := []  # the one being read
var _shot := Projection()  # from the cockpit model's frame to the jet's picture
var _job := -1
var _image: Image


## Takes over the mirrors' glass (material `bow_mirror`) of `model`, drawn over the flight `tv` (null: the sky and the
## jet only). False when the model has none.
func setup(model: Node3D, tv: Node3D) -> bool:
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		for s in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(s)
			if m != null and m.resource_name == "bow_mirror":
				_glass = mi
				_mat.shader = load("res://shared/cockpit/bow_mirror.gdshader")
				mi.set_surface_override_material(s, _mat)
				_middle = _centre(mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX])
	_tv = tv
	return _glass != null


## The middle of the points around the middle of `pts`' width: the middle mirror's of the three.
static func _centre(pts: PackedVector3Array) -> Vector3:
	var box := AABB(pts[0], Vector3.ZERO)
	for p in pts:
		box = box.expand(p)
	var mid := box.get_center().x
	var c := Vector3.ZERO
	var n := 0
	for p in pts:
		if absf(p.x - mid) < box.size.x * 0.15:
			c += p
			n += 1
	return c / n


func _ready() -> void:
	process_priority = 11  # after cockpit3d.gd (10): the jet and its parts are placed
	_view = SubViewport.new()
	_camera = Camera3D.new()
	_view.size = JET_PX
	_view.world_3d = (get_parent() as Node3D).get_world_3d()
	_view.transparent_bg = true
	_view.use_hdr_2d = true  # linear, as the shader takes it
	_view.msaa_3d = Viewport.MSAA_4X
	_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_camera.keep_aspect = Camera3D.KEEP_WIDTH
	_camera.fov = JET_FOV
	_camera.near = 0.05
	_camera.far = 100.0
	_camera.cull_mask = LAYER
	_camera.attributes = CameraAttributesPractical.new()  # the flight's automatic exposure comes after
	_view.add_child(_camera)
	add_child(_view)
	_camera.current = true
	_mark.call_deferred()


## The cockpit-view model's parts put on LAYER (deferred: the model whole), and the sun, which lights only the layers a
## camera sees.
func _mark() -> void:
	if not _own_world():
		return
	if _tv != null:
		_tv.cockpit_origin.viewport.get_node("CockpitWorld/Sun").layers |= LAYER
	for mi: VisualInstance3D in get_parent().get_parent().find_children("*", "VisualInstance3D", true, false):
		mi.layers |= LAYER


## The cockpit is not in the flight's world (IAF_SAFE=cockpit_origin puts it there: the mirrors then show no jet).
func _own_world() -> bool:
	return _tv == null or _tv.cockpit_origin != null


func _process(delta: float) -> void:
	if not _glass.is_visible_in_tree():
		_t = 0.0
		return
	_t -= delta
	var sun := _sun_in_jet()
	if _own_world() and (_t <= 0.0 or (_t < JET_S - TURN_S and sun.dot(_sun_at) < SUN_COS)):
		_t = JET_S
		_sun_at = sun
		_take_jet()
	# The picture stays with the jet while the mirrors rise with the canopy.
	var to_model := (get_parent() as Node3D).global_transform.affine_inverse() * _glass.global_transform
	_mat.set_shader_parameter("to_jet", _shot * Projection(to_model))
	if _tv != null and _tv.get("terrain") != null and _tv.terrain.focus != null:
		_ground(_tv.terrain)


## The way to the sun in the cockpit model's frame (without a flight: up).
func _sun_in_jet() -> Vector3:
	if _tv == null:
		return Vector3.UP
	var sun: Vector3 = _tv.get_node("Sun").global_basis.z
	return ((get_parent() as Node3D).global_basis.orthonormalized().inverse() * sun).normalized()


func _take_jet() -> void:
	_mat.set_shader_parameter("jet", _view.get_texture())
	var g := _glass.global_transform
	var env := _view.world_3d.environment
	if env != null:  # the cockpit's light, without its screen effects
		env = env.duplicate()
		for e in ["ssao", "ssil", "ssr", "sdfgi", "glow", "fog", "volumetric_fog"]:
			env.set(e + "_enabled", false)
		env.adjustment_enabled = false
		env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
		env.tonemap_exposure = 1.0
		_camera.environment = env
	_camera.global_transform = Transform3D(g.basis.orthonormalized() * Basis(Vector3.UP, PI), g * _middle)
	_view.render_target_update_mode = SubViewport.UPDATE_ONCE
	var to_view := _camera.get_camera_transform().affine_inverse() * (get_parent() as Node3D).global_transform
	_shot = _camera.get_camera_projection() * Projection(to_view)


func _ground(terrain: TerrainNode) -> void:
	var p := terrain.focus_at()
	var h = terrain.height_at(p)
	_mat.set_shader_parameter("height", maxf(p.y - (h if h != null else 0.0), 2.0))
	var sun := _tv.get_node("Sun") as DirectionalLight3D
	var env: Environment = (_tv.get_node("WorldEnvironment") as WorldEnvironment).environment
	var sky := env.fog_light_color.srgb_to_linear()
	var fog := sky * env.fog_light_energy
	# Godot's ambient light: the environment's colour, and its share of the sky's mean (the horizon's when not known).
	var clear := env.sky.sky_material as ProceduralSkyMaterial if env.sky != null else null
	if clear != null:
		sky = clear.sky_top_color.srgb_to_linear().lerp(clear.sky_horizon_color.srgb_to_linear(), 0.5)
	var amb := env.ambient_light_color.srgb_to_linear() * env.ambient_light_energy
	amb = amb.lerp(sky * env.background_energy_multiplier, env.ambient_light_sky_contribution)
	var beam := sun.light_color.srgb_to_linear() * sun.light_energy
	var lit := beam * maxf(sun.global_basis.z.y, 0.0)
	var scatter := beam * (env.fog_sun_scatter * PI)  # the fog reads the light before the diffuse's 1 / π
	_mat.set_shader_parameter("light", Vector3(lit.r + amb.r, lit.g + amb.g, lit.b + amb.b))
	_mat.set_shader_parameter("haze", Vector3(fog.r, fog.g, fog.b))
	_mat.set_shader_parameter("sun_haze", Vector3(scatter.r, scatter.g, scatter.b))
	_mat.set_shader_parameter("sun_dir", sun.global_basis.z.normalized())
	_mat.set_shader_parameter("haze_density", env.fog_density)
	_mat.set_shader_parameter("aerial", env.fog_aerial_perspective)
	_mat.set_shader_parameter("view_far", (_tv.camera as Camera3D).far)
	_choose_photo(terrain, p + _glass.global_basis.z.normalized() * AFT_M)
	if _photo.is_empty():
		return
	var tree: TerrainNode = _photo[0]
	var n: Vector3i = _photo[1]
	var at := tree.terrain_to_godot(n.x * tree._span(n.z), n.y * tree._span(n.z)) - p
	var k := 1.0 / tree._span_m(n.z)
	_mat.set_shader_parameter("ground_rect", Vector4(at.x, at.z, k, k))
	var valid := Vector2(tree._theatre[2], tree._theatre[3]) / tree._span(n.z) - Vector2(n.x, n.y)
	_mat.set_shader_parameter("ground_valid", valid.min(Vector2.ONE))


## The coarse photo under `p`, read on a worker; the one before stays until it is there.
func _choose_photo(terrain: TerrainNode, p: Vector3) -> void:
	if _job >= 0:
		if not WorkerThreadPool.is_task_completed(_job):
			return
		_wait()
		if _image != null:
			_photo = _next
			_mat.set_shader_parameter("ground", ImageTexture.create_from_image(_image))
	var want := terrain.photo_node(p, PHOTO_LEVEL)
	if want.is_empty() or want == _next:
		return
	_next = want
	var file: String = want[0].photo_file(want[1])
	_job = WorkerThreadPool.add_task(func() -> void: _image = TerrainNode.load_colour(file), false, "mirror photo")


func _wait() -> void:
	WorkerThreadPool.wait_for_task_completion(_job)
	_job = -1


func _exit_tree() -> void:
	if _job >= 0:
		_wait()
