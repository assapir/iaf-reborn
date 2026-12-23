# Clouds Volumetric (ours, Preferences > Graphics → MORE "Clouds"; docs/rendering.md §2.1). Raymarched clouds in place
# of the original's flat layer: fair-weather cumulus when dry, the rain's deck (weather.gd) in the rain, which the jet
# can fly into and climb out of. A compositor effect (Effect, on the cockpit and chase cameras) marches them at half
# the 3D view's width and height after the opaque scene (clouds_march.glsl), into a texture a full-screen quad lays
# over the 3D view as its first transparent thing (clouds_composite.gdshader): the 2D cockpit and HUD stay on top. The
# effects, sparks and light points behind a cloud fade by the light it lets through (clouds_behind.gdshaderinc reads the
# same textures).
# Needs a RenderingDevice (Forward+ / Mobile); terrain_view.gd makes the node while the choice is Volumetric.
extends Node3D

## The quad's visual layer (20): the EO sensor's camera leaves it out (its view has no clouds of its own).
const LAYER := 1 << 19
## The layers of Modern IAF's outside views' own quads (11 to 18, modern-iaf/flight/monitor_window.gd): every other
## camera of the flight's world leaves them out.
const VIEW_LAYER_0 := 10
const VIEW_LAYERS := 0xff << VIEW_LAYER_0
## Fair-weather cumulus (cumulus humilis / mediocris): base and top (m above Weather.ground_ref), coverage 0..1 and the
## extinction (1/m) of density 1 (docs/rendering.md §2.1).
const CUMULUS := {"base": 1200.0, "top": 2500.0, "cover": 0.3, "ext": 0.12}
## The rain's deck per level: coverage and extinction (3 / 0.02 = 150 m inside, as Weather.DECK_FOG).
const DECK := {"light": {"cover": 0.93, "ext": 0.02}, "heavy": {"cover": 1.0, "ext": 0.025}}
## The farthest distance marched (m): the cumulus fade into the haze before it; the deck reaches the horizon.
const FAR_CUMULUS := 90000.0
const FAR_DECK := 200000.0
## The new frame's share in the temporal blend (each pixel marches every fourth frame: INTERLEAVE).
const BLEND := 0.25
## A quarter of the cloud pixels march each frame, each 2 × 2 block's in turn; the others reproject the last frames'.
const INTERLEAVE := true
## The moonlit clouds at night: the light on them as the original layer's night colour (cloud_layer.gd NIGHT_ATMO,
## linear), the moon's on their tops, the sky's from above, the ground's from below (shares of it).
const NIGHT := Color(0.045, 0.055, 0.095)
const NIGHT_MOON := 0.3
const NIGHT_TOP := 0.4
const NIGHT_BOTTOM := 0.15
## Modern IAF: the night's light on the clouds against the full moon's (terrain_view.gd _real_night); 1 = as NIGHT.
static var night_level := 1.0
## The towns' light on the clouds from below at night (light pollution; as cloud_layer.gd GLOW_GAIN).
const GLOW_GAIN := 0.8

const Weather := preload("res://shared/terrain/weather.gd")
const CityLights := preload("res://shared/terrain/city_lights.gd")

## One per viewport drawing the clouds: {effect, comp, cams, color, dist (Texture2DRD), mat, quad}. A view's quad
## draws only in a 3D view of its effect's size: another viewport of the same world (a screenshot's) would show the
## wrong clouds.
var views: Array[Dictionary] = []
## The infrared pictures' clouds (clouds_ir.gdshader): one quad for all their cameras,
## with the first view's shape noise.
var ir_mat := ShaderMaterial.new()
var _ir_quad: MeshInstance3D
var _ir_shape := Texture3DRD.new()
var _wind := Vector3.ZERO
## The floating origin (terrain_view.gd render_shift): the clouds and the towns' glow stay put in the scene frame.
var shift := Vector3.ZERO
## Set once this GPU could not make the cloud textures (Effect.failed): the original layer for the rest of the run.
static var unavailable := false


## Makes the clouds' compute shaders and pipelines on a worker task (the shader warm-up calls it while the menus are
## idle, shader_warmup.gd): on a first start their compile is seconds, which the flight's first clouds frame then
## skips. Once per run, with Clouds Volumetric; nothing without a RenderingDevice.
static func prepare() -> void:
	if Settings.clouds == "volumetric" and Effect.task < 0 and Effect.made.is_empty() and supported():
		var spirv := {}
		for path in [Effect.NOISE, Effect.MARCH]:
			spirv[path] = (load(path) as RDShaderFile).get_spirv()
		Effect.task = WorkerThreadPool.add_task(Effect.make.bind(spirv), false, "clouds shaders")


## Joins prepare()'s task and frees what no flight took (at exit: no pool task or device object left behind).
static func finish_prepare() -> void:
	Effect.join()
	var rd := RenderingServer.get_rendering_device()
	for k in Effect.made:
		rd.free_rid(Effect.made[k][0])  # its pipeline goes with it
	Effect.made.clear()


## Whether this renderer can draw them (a RenderingDevice: not the Compatibility renderer, not headless) and this GPU
## made their textures.
static func supported() -> bool:
	return RenderingServer.get_rendering_device() != null and not unavailable


## The floating origin moved to `to` by `d` (terrain_view.gd _rebase): the march's history keeps its clouds.
func rebase(to: Vector3, d: Vector3) -> void:
	shift = to
	for w in views:
		w.effect.rebase(d)


## The cameras of one viewport that draw the clouds (the flight's: the cockpit's and the chase camera; a screenshot
## helper's viewport its own): their own effect, textures and quad.
## `layer` the quad's visual layer (a Modern IAF outside view's own: modern-iaf/flight/monitor_window.gd); `effects`:
## the effects behind a cloud read this view's textures (the main view's, the last attached with it).
func attach(cams: Array[Camera3D], layer := LAYER, effects := true) -> void:
	var v := {"effect": Effect.new(), "comp": Compositor.new(), "cams": cams, "effects": effects}
	v.comp.compositor_effects = [v.effect]
	v.color = Texture2DRD.new()
	v.dist = Texture2DRD.new()
	v.mat = ShaderMaterial.new()
	v.mat.shader = load("res://shared/terrain/clouds_composite.gdshader")
	# The first transparent thing drawn: the smoke, the rain and the effects over it.
	v.mat.render_priority = Material.RENDER_PRIORITY_MIN
	v.mat.set_shader_parameter("clouds", v.color)
	v.mat.set_shader_parameter("cloud_dist", v.dist)
	# The effects, sparks and light points behind a cloud show by the light it lets through (clouds_behind.gdshaderinc):
	# the last viewport attached with `effects`.
	if effects:
		RenderingServer.global_shader_parameter_set("clouds_light", v.color)
		RenderingServer.global_shader_parameter_set("clouds_dist", v.dist)
		RenderingServer.global_shader_parameter_set("clouds_on", 1.0)
	v.quad = _screen_quad(v.mat, layer)
	for c in cams:
		c.compositor = v.comp
	views.append(v)


## A quad over the whole picture of the cameras that see `layer` (its shader places it), hidden.
func _screen_quad(mat: ShaderMaterial, layer: int) -> MeshInstance3D:
	var q := MeshInstance3D.new()
	q.mesh = QuadMesh.new()
	q.material_override = mat
	q.layers = layer
	q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	q.custom_aabb = AABB(Vector3.ONE * -1e7, Vector3.ONE * 2e7)
	q.visible = false
	add_child(q)
	return q


## The infrared pictures' clouds this frame: `deck` the layer's base and top (m), the cumulus only (the rain's deck has
## its floor, weather.gd).
func _update_ir(row: Dictionary, deck: Vector2, dry: bool) -> void:
	if _ir_quad == null:
		if not Settings.modern_mfds():
			return  # the 1998 game has no infrared pictures
		if views.is_empty() or not views[0].effect._shape.is_valid():
			return
		_ir_shape.texture_rd_rid = views[0].effect._shape
		ir_mat.shader = load("res://shared/terrain/clouds_ir.gdshader")
		ir_mat.render_priority = Material.RENDER_PRIORITY_MIN
		ir_mat.set_shader_parameter("shape_tex", _ir_shape)
		_ir_quad = _screen_quad(ir_mat, 1)
	_ir_quad.visible = dry
	ir_mat.set_shader_parameter("layer", Vector4(deck.x, deck.y, row.cover, row.ext))
	ir_mat.set_shader_parameter("offset", Vector2(_wind.x + shift.x, _wind.z + shift.z))


func _exit_tree() -> void:
	_ir_shape.texture_rd_rid = RID()
	RenderingServer.global_shader_parameter_set("clouds_on", 0.0)
	for v in views:
		v.color.texture_rd_rid = RID()
		v.dist.texture_rd_rid = RID()
		for c in v.cams:
			if is_instance_valid(c) and c.compositor == v.comp:
				c.compositor = null


## Each frame: the clouds' layer (the rain's deck or the cumulus), the light (the sun node, the ambient, the sky), the
## fog and the wind (scene m/s), whether it is night (the moon's light); and the textures' size when the 3D view's
## changed. Returns false when the GPU cannot make the cloud textures (logged once): the caller puts the original layer
## in their place (supported() is then false).
func update(env: Environment, sun: DirectionalLight3D, wind: Vector3, delta: float, night := false) -> bool:
	for w in views:
		var ef: Effect = w.effect
		if ef.failed != "":
			if not unavailable:
				print("clouds: Volumetric off, the GPU cannot make %s: the original cloud layer instead" % ef.failed)
			unavailable = true
			return false
		if ef.want != ef.size and ef.want != Vector2i.ZERO:
			RenderingServer.call_on_render_thread(ef.resize.bind(ef.want))
			# Texture2DRD keeps views of the textures it shows and frees them when it takes new ones: the old
			# textures (Effect.retired) go after it let go of them. Freed first, their views went with them and the
			# swap freed them a second time ("Attempted to free invalid ID" at every resize after the first: the
			# Mac's window settling during the loading, 2026-11-11).
			# Assumes the default thread model (call_on_render_thread runs at once): with a separate render thread,
			# resize, both swaps and free_retired must go in one render-thread callable.
			w.color.texture_rd_rid = ef.a_color
			w.dist.texture_rd_rid = ef.a_dist
			RenderingServer.call_on_render_thread(ef.free_retired)
			if ef.failed != "":
				continue
			w.mat.set_shader_parameter("full", Vector2(ef.full))
			# The effects' (clouds_behind.gdshaderinc): the global takes the new textures only when set again.
			if w == views.filter(func(x): return x.effects).back():
				RenderingServer.global_shader_parameter_set("clouds_light", w.color)
				RenderingServer.global_shader_parameter_set("clouds_dist", w.dist)
				RenderingServer.global_shader_parameter_set("clouds_full", Vector2(ef.full))
		w.quad.visible = ef.size != Vector2i.ZERO
	_wind -= wind * delta
	var l := Weather.level()
	var row: Dictionary = CUMULUS
	var deck := Vector2(CUMULUS.base, CUMULUS.top) + Vector2.ONE * Weather.ground_ref
	if not l.is_empty():
		row = DECK[Settings.rain if Settings.flight_weather.is_empty() else Settings.flight_weather]
		deck = Weather.deck()
	_update_ir(row, deck, l.is_empty())
	var atmo := env.sky != null and env.sky.sky_material is ShaderMaterial
	var e := env.ambient_light_energy
	var fog := env.fog_light_color.srgb_to_linear()
	# The light from above and below. With the Atmospheric sky (by day) the shader takes the sky's own from above and
	# the ground's bounce (the ambient colour) from below; else the fog colour (the horizon's, grey in the rain) by the
	# ambient energy (the time of day's factor), half of it from below.
	var top := fog * e
	var bottom := env.ambient_light_color.srgb_to_linear() * e if atmo else top * 0.5
	var sun_c := sun.light_color.srgb_to_linear() * sun.light_energy
	if night:  # dim and blue-grey as the original's night layer, whatever the moon's light on the ground
		sun_c = NIGHT * NIGHT_MOON * night_level
		top = NIGHT * NIGHT_TOP * night_level
		bottom = NIGHT * NIGHT_BOTTOM * night_level
	var sd := sun.global_basis.z
	# The Atmospheric sky's own values (null until RenderOptions first sets them).
	var overcast = env.sky.sky_material.get_shader_parameter("overcast") if atmo else null
	var alt = env.sky.sky_material.get_shader_parameter("altitude") if atmo else null
	overcast = 0.0 if overcast == null else float(overcast)
	alt = 0.0 if alt == null else float(alt)
	var gr := CityLights.glow_rect
	var gt := CityLights.glow_texture
	var glow := RenderingServer.texture_get_rd_texture(gt.get_rid()) if gt != null else RID()
	var p := PackedFloat32Array()
	p.resize(36)
	var v := [
		[sd.x, sd.y, sd.z, 1.0 if atmo else 0.0],
		[sun_c.r, sun_c.g, sun_c.b, 0.0],
		[top.r, top.g, top.b, overcast],
		[bottom.r, bottom.g, bottom.b, alt],
		[fog.r, fog.g, fog.b, env.fog_density],
		[deck.x, deck.y, float(row.cover), float(row.ext)],
		[_wind.x + shift.x, _wind.z + shift.z, 0.0 if l.is_empty() else 1.0, FAR_CUMULUS if l.is_empty() else FAR_DECK],
		[gr.x - shift.x, gr.y - shift.z, gr.z, gr.w],
		[CityLights.glow_strength if CityLights.glow_texture != null else 0.0, GLOW_GAIN, 0.0, 0.0],
	]
	for i in v.size():
		for j in 4:
			p[i * 4 + j] = v[i][j]
	for w in views:
		w.effect.glow = glow
		w.effect.params = p
	return true


## The compositor effect: the noises once, then each frame the march into the history textures.
class Effect:
	extends CompositorEffect

	var rd: RenderingDevice
	## Light and layer values from the main thread (update()), 9 vec4s.
	## The towns' glow map (city_lights.gd) on the RenderingDevice; invalid: none.
	var params := PackedFloat32Array()
	var glow := RID()
	## The cloud textures' size, and the size the 3D view asks for (set while drawing, made on the main thread).
	var size := Vector2i.ZERO
	var want := Vector2i.ZERO
	## The 3D view's (internal) size the clouds were made for.
	var full := Vector2i.ZERO
	## The history (shown) and this frame's textures: colour (rgb the clouds' light, a their transmittance) and
	## distances (the clouds', the scene's).
	var a_color := RID()
	var a_dist := RID()
	var _b_color := RID()
	var _b_dist := RID()
	var _shape := RID()
	var _detail := RID()
	var _march := RID()
	var _pipe := RID()
	var _ubo := RID()
	var _lin_rep := RID()
	var _lin := RID()
	var _near := RID()
	var _none := RID()
	var _frame := 0
	var _prev_vp := Projection.IDENTITY
	var _valid := false
	## The last march's camera position and its sun direction, the layer's coverage and extinction and its mode
	## (params 0..2, 22, 23, 26; not its base and top, which follow the ground): a jump drops the history (_jumped).
	var _prev_cam := Vector3.ZERO
	var _prev_light := PackedFloat32Array()
	## The last shown textures (a_color, a_dist) after a resize, freed once the Texture2DRDs took the new ones.
	var retired: Array[RID] = []
	## What the GPU could not make ("" while all is well): the clouds give way to the original layer.
	var failed := ""
	## Benches (_clouds_shot.gd): GPU timestamps around the march ("clouds march" / "clouds march end").
	static var timing := false
	const NOISE := "res://shared/terrain/clouds_noise.glsl"
	const MARCH := "res://shared/terrain/clouds_march.glsl"
	## The shaders and pipelines prepare() made, by path: [shader, pipeline]; the first effect takes them.
	static var made := {}
	static var task := -1

	## prepare()'s task: each shader and its pipeline, from the SPIR-V by path.
	static func make(spirv: Dictionary) -> void:
		var rd := RenderingServer.get_rendering_device()
		var out := {}
		for path in spirv:
			var sh := rd.shader_create_from_spirv(spirv[path])
			out[path] = [sh, rd.compute_pipeline_create(sh)]
		made = out

	## Waits for prepare()'s task, if one runs.
	static func join() -> void:
		if task >= 0:
			WorkerThreadPool.wait_for_task_completion(task)
			task = -1

	func _init() -> void:
		effect_callback_type = EFFECT_CALLBACK_TYPE_PRE_TRANSPARENT
		access_resolved_depth = true
		rd = RenderingServer.get_rendering_device()
		RenderingServer.call_on_render_thread(_setup)

	func _notification(what: int) -> void:
		if what == NOTIFICATION_PREDELETE and rd != null:
			# Not free_retired(): a RefCounted's own methods cannot be called in its PREDELETE.
			var own := [a_color, a_dist, _b_color, _b_dist, _shape, _detail, _march, _ubo, _lin_rep, _lin, _near, _none]
			for r in retired + own:
				if r.is_valid():
					rd.free_rid(r)

	## The shader at `path` and its compute pipeline: prepare()'s, else made now.
	func _shader(path: String) -> Array[RID]:
		join()
		if made.has(path):
			var m: Array = made[path]
			made.erase(path)
			return [m[0], m[1]]
		var sh := rd.shader_create_from_spirv((load(path) as RDShaderFile).get_spirv())
		return [sh, rd.compute_pipeline_create(sh)]

	func _sampler(filter: RenderingDevice.SamplerFilter, repeat: bool) -> RID:
		var s := RDSamplerState.new()
		s.min_filter = filter
		s.mag_filter = filter
		var m := (
			RenderingDevice.SAMPLER_REPEAT_MODE_REPEAT if repeat else RenderingDevice.SAMPLER_REPEAT_MODE_CLAMP_TO_EDGE
		)
		s.repeat_u = m
		s.repeat_v = m
		s.repeat_w = m
		return rd.sampler_create(s)

	## A storage texture; invalid (and `failed` set) when the GPU lacks the format for that use, without an error.
	func _texture(fmt: RenderingDevice.DataFormat, w: int, h: int, d: int) -> RID:
		var f := RDTextureFormat.new()
		f.format = fmt
		f.texture_type = RenderingDevice.TEXTURE_TYPE_3D if d > 1 else RenderingDevice.TEXTURE_TYPE_2D
		f.width = w
		f.height = h
		f.depth = d
		f.usage_bits = (
			RenderingDevice.TEXTURE_USAGE_STORAGE_BIT
			| RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT
			| RenderingDevice.TEXTURE_USAGE_CAN_COPY_FROM_BIT
			| RenderingDevice.TEXTURE_USAGE_CAN_COPY_TO_BIT
		)
		var t := RID()
		if rd.texture_is_format_supported_for_usage(fmt, f.usage_bits):
			t = rd.texture_create(f, RDTextureView.new())
		if not t.is_valid() and failed == "":
			failed = "a %d x %d x %d storage texture of format %d" % [w, h, d, fmt]
		return t

	## The noises (clouds_noise.glsl), the march's pipeline, the samplers and the parameters' buffer.
	func _setup() -> void:
		if rd == null:
			return
		var made_noise := _shader(NOISE)
		var noise := made_noise[0]
		var npipe := made_noise[1]
		_shape = _texture(RenderingDevice.DATA_FORMAT_R8G8B8A8_UNORM, 128, 128, 128)
		_detail = _texture(RenderingDevice.DATA_FORMAT_R8G8B8A8_UNORM, 32, 32, 32)
		if failed != "":
			rd.free_rid(noise)
			return
		for job in [[_shape, 0.0, 128], [_detail, 1.0, 32]]:
			var u := RDUniform.new()
			u.uniform_type = RenderingDevice.UNIFORM_TYPE_IMAGE
			u.binding = 0
			u.add_id(job[0])
			var set_rid := rd.uniform_set_create([u], noise, 0)
			var pc := PackedFloat32Array([job[1], job[2], 0.0, 0.0]).to_byte_array()
			var cl := rd.compute_list_begin()
			rd.compute_list_bind_compute_pipeline(cl, npipe)
			rd.compute_list_bind_uniform_set(cl, set_rid, 0)
			rd.compute_list_set_push_constant(cl, pc, pc.size())
			var g: int = job[2] / 4
			rd.compute_list_dispatch(cl, g, g, g)
			rd.compute_list_end()
		rd.free_rid(noise)  # its pipeline and sets go with it
		var made_march := _shader(MARCH)
		_march = made_march[0]
		_pipe = made_march[1]
		_ubo = rd.uniform_buffer_create(92 * 4)
		_none = _texture(RenderingDevice.DATA_FORMAT_R8G8B8A8_UNORM, 1, 1, 1)
		_lin_rep = _sampler(RenderingDevice.SAMPLER_FILTER_LINEAR, true)
		_lin = _sampler(RenderingDevice.SAMPLER_FILTER_LINEAR, false)
		_near = _sampler(RenderingDevice.SAMPLER_FILTER_NEAREST, false)

	## The cloud textures at `s` (called on the render thread from the main thread's update()). The shown ones (a_color,
	## a_dist) go to `retired`: a Texture2DRD still holds views of them until update() hands it the new ones.
	func resize(s: Vector2i) -> void:
		for r in [_b_color, _b_dist]:
			if r.is_valid():
				rd.free_rid(r)
		retired.append_array([a_color, a_dist])
		a_color = _texture(RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT, s.x, s.y, 1)
		_b_color = _texture(RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT, s.x, s.y, 1)
		a_dist = _texture(RenderingDevice.DATA_FORMAT_R32G32_SFLOAT, s.x, s.y, 1)
		_b_dist = _texture(RenderingDevice.DATA_FORMAT_R32G32_SFLOAT, s.x, s.y, 1)
		if failed != "":
			retired.append_array([a_color, a_dist, _b_color, _b_dist])
			a_color = RID()
			a_dist = RID()
			_b_color = RID()
			_b_dist = RID()
			size = Vector2i.ZERO
			return
		rd.texture_clear(a_color, Color(0, 0, 0, 1), 0, 1, 0, 1)
		size = s
		_valid = false

	## Frees the textures resize() retired (on the render thread, after the Texture2DRDs let go of them).
	func free_retired() -> void:
		for r in retired:
			if r.is_valid():
				rd.free_rid(r)
		retired.clear()

	## The global frame moved by −d (the floating origin): the last frame's camera and projection in the new frame.
	func rebase(d: Vector3) -> void:
		_prev_vp = _prev_vp * Projection(Transform3D(Basis.IDENTITY, d))
		_prev_cam -= d

	## Whether the history shows other clouds or another light than this frame's: the camera moved more than 500 m
	## since the last march (another jet's view, a mission's start; a jet at Mach 2 flies 35 m in a 20 fps frame), the
	## sun turned by more than 2° (a time-of-day jump), or the layer's kind changed (the rain set). The history test
	## (the scene's depth) can't see these: kept, the last clouds stayed for the 16 frames the history takes to fade,
	## and in a window that draws seldom much longer (the white noon patch over a sunset in _clouds_shot.gd,
	## 2026-11-02).
	func _jumped(origin: Vector3, light: PackedFloat32Array) -> bool:
		if _prev_light.size() != light.size() or origin.distance_to(_prev_cam) > 500.0:
			return true
		var sd := Vector3(light[0], light[1], light[2])
		if sd.dot(Vector3(_prev_light[0], _prev_light[1], _prev_light[2])) < cos(deg_to_rad(2.0)):
			return true
		for i in range(3, light.size()):
			if absf(light[i] - _prev_light[i]) > 1e-3 * maxf(absf(light[i]), 1.0):
				return true
		return false

	func _uniform(type: RenderingDevice.UniformType, binding: int, ids: Array) -> RDUniform:
		var u := RDUniform.new()
		u.uniform_type = type
		u.binding = binding
		for i in ids:
			u.add_id(i)
		return u

	func _render_callback(_type: int, render_data: RenderData) -> void:
		if rd == null or not _pipe.is_valid() or params.size() < 36 or failed != "":
			return
		var sb := render_data.get_render_scene_buffers() as RenderSceneBuffersRD
		var sd := render_data.get_render_scene_data() as RenderSceneDataRD
		if sb == null or sd == null:
			return
		var full := sb.get_internal_size()
		want = (full + Vector2i.ONE) / 2
		self.full = full
		if want != size:
			return
		var cam := sd.get_cam_transform()
		var proj := sd.get_view_projection(0)
		var vp := proj * Projection(cam.affine_inverse())
		var f := PackedFloat32Array()
		for m in [proj.inverse(), Projection(cam), _prev_vp]:
			for c in 4:
				var col: Vector4 = m[c]
				f.append_array([col.x, col.y, col.z, col.w])
		f.append_array([cam.origin.x, cam.origin.y, cam.origin.z, float(_frame % 1024)])
		var p := params.duplicate()
		var light := PackedFloat32Array([p[0], p[1], p[2], p[22], p[23], p[26]])
		if _jumped(cam.origin, light):
			_valid = false
		_prev_cam = cam.origin
		_prev_light = light
		p[7] = 1.0 if _valid else 0.0  # sun_col.w: the history holds the last frame
		f.append_array(p.slice(0, 28))
		f.append_array([float(size.x), float(size.y), BLEND, 1.0 if INTERLEAVE else 0.0])
		f.append_array(p.slice(28))
		var bytes := f.to_byte_array()
		rd.buffer_update(_ubo, 0, bytes.size(), bytes)
		var depth := sb.get_depth_layer(0, false)
		var us := [
			_uniform(RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE, 0, [_lin_rep, _shape]),
			_uniform(RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE, 1, [_lin_rep, _detail]),
			_uniform(RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE, 2, [_near, depth]),
			_uniform(RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE, 3, [_lin, a_color]),
			_uniform(RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE, 4, [_near, a_dist]),
			_uniform(RenderingDevice.UNIFORM_TYPE_IMAGE, 5, [_b_color]),
			_uniform(RenderingDevice.UNIFORM_TYPE_IMAGE, 6, [_b_dist]),
			_uniform(RenderingDevice.UNIFORM_TYPE_UNIFORM_BUFFER, 7, [_ubo]),
			_uniform(
				RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE,
				8,
				[_lin, glow if rd.texture_is_valid(glow) else _none]
			),
		]
		var set_rid := UniformSetCacheRD.get_cache(_march, 0, us)
		if timing:
			rd.capture_timestamp("clouds march")
		var cl := rd.compute_list_begin()
		rd.compute_list_bind_compute_pipeline(cl, _pipe)
		rd.compute_list_bind_uniform_set(cl, set_rid, 0)
		rd.compute_list_dispatch(cl, (size.x + 15) / 16, (size.y + 15) / 16, 1)  # a 2 × 2 block an invocation
		rd.compute_list_end()
		var s3 := Vector3(size.x, size.y, 1)
		rd.texture_copy(_b_color, a_color, Vector3.ZERO, Vector3.ZERO, s3, 0, 0, 0, 0)
		rd.texture_copy(_b_dist, a_dist, Vector3.ZERO, Vector3.ZERO, s3, 0, 0, 0, 0)
		if timing:
			rd.capture_timestamp("clouds march end")
		_prev_vp = vp
		_frame += 1
		_valid = true
