# Ours (Modern IAF, Settings.cockpit_at_origin(); docs/cockpit.md "Cockpit at the origin"): the cockpit-view model
# (terrain_view.gd own_bc, with the 3D cockpit in it) drawn in its own world about the origin, so its vertices keep
# float32's micrometres however far the jet flies from the flight's start. In the flight's world they round to the
# step of the jet's position (3.1 mm 30 km out, 4.4 mm at 60 km: the whole cockpit jumped against the eye, the Mac play
# test's finding 25). A SubViewport the size of the screen draws that world through a camera that copies the flight
# camera's place in the rig, its projection and the rig's attitude (the world's orientation is kept, so the sun and
# the environment need no turning). Its picture, linear and untonemapped with its alpha, is laid over the flight's 3D
# view by a full-screen quad in that view (cockpit_composite.gdshader), so the flight's exposure and tonemap apply.
#   - `rig`: the cockpit world's stand-in for the flight's rig (own_bc's parent), at the origin with the rig's basis;
#   - `camera`: the cockpit world's eye (cockpit3d.gd projects the HUD glass and the screens' clicks through it);
#   - the Sun: the flight's sun copied each frame (the cockpit's shadows, one orthogonal map over SHADOW_M);
#   - the environment: the flight's (the same ambient light and sky), without fog, tonemap or glow (the flight's apply).
# The flight's world keeps its lights for itself: a light there (a flare, a muzzle flash, the airbase lamps) does not
# reach the cockpit (inferred: none is near enough to matter for the cockpit's own lit panels).
extends Node

## The cockpit sun's shadow range, m: the canopy frame, the HUD and the seat over the panel (the eye in the middle).
const SHADOW_M := 8.0
## The flight environment's settings the cockpit world leaves out: fog over a metre is nothing; the tonemap, the
## exposure, the glow and the adjustments are the flight's, applied once over both (cockpit_composite.gdshader). The
## sky's radiance (the ambient light) is updated once a second (ENV_SYNC_S), as the flight's sun colour moves.
const ENV_OFF := {
	"fog_enabled": false,
	"volumetric_fog_enabled": false,
	"tonemap_mode": Environment.TONE_MAPPER_LINEAR,
	"tonemap_exposure": 1.0,
	"tonemap_white": 1.0,
	"glow_enabled": false,
	"adjustment_enabled": false,
}
const ENV_SYNC_S := 1.0
## The sharp layer (cockpit_sharp.gdshader): the cockpit at the window's resolution while the view is upscaled.
const SHARP := true
## The sharp layer's probe (cockpit_probe.gdshader PROBE_L, PROBE_PX), its exposure table's size and AgX's log range
## (cockpit_sharp.gdshader).
const PROBE_L := 0.18
const PROBE_PX := 8.0
## Frames from the grey's first to the sharp layer's (the upscaler's history of the corner).
const SETTLE := 4
const LUT_N := 256
const AGX_LO := -12.47393
const AGX_HI := 4.026069

var rig := Node3D.new()
var camera := Camera3D.new()
var viewport := SubViewport.new()
var _world_camera: Camera3D
var _world_rig: Node3D
var _sun := DirectionalLight3D.new()
var _world_sun: DirectionalLight3D
var _env: WorldEnvironment
var _cockpit_env := Environment.new()
var _sky := Sky.new()
var _sync_t := INF
var _quad: MeshInstance3D
var _mask: MeshInstance3D
var _probe := MeshInstance3D.new()  # the sharp layer's exposure grey (cockpit_probe.gdshader)
var _shown: Node3D  # the node whose visibility switches the cockpit world on (own_bc)
## While the 3D view is upscaled: the cockpit's picture again at the window's resolution (cockpit_sharp.gdshader), on a
## canvas layer under all the others (the canopy's rain, the cloud whiteout and the goggles at -1 stay over it).
var _sharp := CanvasLayer.new()
var _sharp_mat := ShaderMaterial.new()
var _settle := 0
var _bcs := Vector3.INF  # the adjustments the sharp layer's tone map was given


## Builds the cockpit world beside `world_camera` (a child of `world_rig`), lit by `sun` and `env`.
func setup(world_camera: Camera3D, world_rig: Node3D, sun: DirectionalLight3D, env: WorldEnvironment) -> void:
	name = "CockpitOrigin"
	process_priority = 5  # after the flight scene placed its camera, before cockpit3d.gd (10) projects through ours
	_world_camera = world_camera
	_world_rig = world_rig
	_world_sun = sun
	_env = env
	viewport.world_3d = World3D.new()
	viewport.transparent_bg = true
	viewport.use_hdr_2d = true  # linear and unclamped: the flight's tonemap comes after
	viewport.handle_input_locally = false
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	var root := Node3D.new()
	root.name = "CockpitWorld"
	viewport.add_child(root)
	# The sun's shadow over the cockpit only (its world holds nothing else): one map over SHADOW_M.
	_sun.name = "Sun"
	_sun.shadow_enabled = sun != null and sun.shadow_enabled
	_sun.shadow_blur = sun.shadow_blur if sun != null else 1.0
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	_sun.directional_shadow_max_distance = SHADOW_M
	root.add_child(_sun)
	rig.name = "Rig"
	root.add_child(rig)
	camera.name = "Camera"
	rig.add_child(camera)
	camera.current = true
	add_child(viewport)
	# The main view's only, as the clouds' quad: the EO sensor's camera shares the flight's world and leaves this layer
	# out (terrain_view.gd _update_eo_view), so the cockpit is not laid over the TV picture on the MFD.
	_quad = overlay(viewport.get_texture(), preload("res://shared/terrain/volumetric_clouds.gd").LAYER)
	_quad.visible = false
	world_camera.add_child(_quad)
	_mask = mask(viewport.get_texture(), _quad.layers)
	_mask.visible = false
	world_camera.add_child(_mask)
	var probe_mat := ShaderMaterial.new()
	probe_mat.shader = load("res://shared/cockpit/cockpit_probe.gdshader")
	_probe.mesh = _quad.mesh
	_probe.material_override = probe_mat
	_probe.extra_cull_margin = _quad.extra_cull_margin
	_probe.cast_shadow = _quad.cast_shadow
	_probe.layers = _quad.layers
	_probe.visible = false
	world_camera.add_child(_probe)
	_sharp_mat.shader = load("res://shared/cockpit/cockpit_sharp.gdshader")
	_sharp_mat.set_shader_parameter("cockpit", viewport.get_texture())
	var copy := BackBufferCopy.new()  # the probe's corner only (cockpit_sharp.gdshader FILL), not the whole screen
	copy.copy_mode = BackBufferCopy.COPY_MODE_RECT
	copy.rect = Rect2(0, 0, 32, 32)  # FILL and the pixel next to it
	var rect := ColorRect.new()
	rect.material = _sharp_mat
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sharp.layer = -2
	_sharp.visible = false
	_sharp.add_child(copy)
	_sharp.add_child(rect)
	add_child(_sharp)


## The sharp layer's exposure by the probe's grey (cockpit_sharp.gdshader): texel i of LUT_N holds the exposure under
## which its tone map (with the adjustments `bcs`) shows PROBE_L as i / (LUT_N - 1), found by bisection over 2^-4 … 2^4.
static func exposure_lut(bcs: Vector3) -> ImageTexture:
	var img := Image.create_empty(LUT_N, 1, false, Image.FORMAT_RF)
	for i in LUT_N:
		var a := -4.0
		var b := 4.0
		for _k in 20:
			var m := 0.5 * (a + b)
			if grey_tonemap(PROBE_L * pow(2.0, m), bcs) < float(i) / (LUT_N - 1):
				a = m
			else:
				b = m
		img.set_pixel(i, 0, Color(pow(2.0, 0.5 * (a + b)), 0.0, 0.0))
	return ImageTexture.create_from_image(img)


## cockpit_sharp.gdshader's tone map of a grey `v` (linear) -> display (the AgX matrices keep a grey grey).
static func grey_tonemap(v: float, bcs: Vector3) -> float:
	var x := clampf((log(maxf(v, 1e-10)) / log(2.0) - AGX_LO) / (AGX_HI - AGX_LO), 0.0, 1.0)
	x = 15.5 * x ** 6 - 40.14 * x ** 5 + 31.96 * x ** 4 - 6.868 * x ** 3 + 0.4298 * x * x + 0.1191 * x - 0.00232
	var l := clampf(x, 0.0, 1.0) ** 2.2
	var s := 12.92 * l if l < 0.0031308 else 1.055 * l ** (1.0 / 2.4) - 0.055
	return (s * bcs.x - 0.5) * bcs.y + 0.5


## A full-screen quad on visual layer `layers` that lays the cockpit's picture `tex` over a view as its last
## transparent thing (cockpit_composite.gdshader); the main view's, and each Modern IAF side view's
## (modern-iaf/flight/monitor_window.gd).
static func overlay(tex: Texture2D, layers: int) -> MeshInstance3D:
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shared/cockpit/cockpit_composite.gdshader")
	mat.set_shader_parameter("cockpit", tex)
	mat.render_priority = Material.RENDER_PRIORITY_MAX  # the last transparent thing drawn
	var q := MeshInstance3D.new()
	q.mesh = QuadMesh.new()
	q.material_override = mat
	q.extra_cull_margin = 16384.0  # never culled
	q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	q.layers = layers
	return q


## A full-screen quad on visual layer `layers` that hides the view's world where the cockpit's picture `tex` covers it
## (cockpit_mask.gdshader): overlay()'s, whose place in the view it shares.
static func mask(tex: Texture2D, layers: int) -> MeshInstance3D:
	var q := overlay(tex, layers)
	q.name = "Mask"
	q.material_override = ShaderMaterial.new()
	q.material_override.shader = load("res://shared/cockpit/cockpit_mask.gdshader")
	q.material_override.set_shader_parameter("cockpit", tex)
	return q


## Whether `vp` may take the mask: not with TAA or a temporal upscaler, whose history of a pixel goes by the depth and
## the motion under the cockpit, nor with the volumetric clouds, whose history goes by the depth (a head turn would
## uncover pixels without one). A spatial upscaler works on the finished picture.
static func masks(vp: Viewport) -> bool:
	return (
		not vp.use_taa
		and Settings.clouds != "volumetric"
		and (
			vp.scaling_3d_mode
			in [
				Viewport.SCALING_3D_MODE_BILINEAR,
				Viewport.SCALING_3D_MODE_FSR,
				Viewport.SCALING_3D_MODE_METALFX_SPATIAL
			]
		)
	)


## The cockpit world is drawn while `node` (own_bc, a child of `rig`) is visible.
func show_with(node: Node3D) -> void:
	_shown = node


## True while the cockpit's world is drawn over the main view (the cockpit view: own_bc shown, the flight's camera
## current), worked out now, so a caller before this node's _process sees this frame's state.
func drawn() -> bool:
	return is_instance_valid(_shown) and _shown.visible and _world_camera.current


## A flight-world camera transform `xf` as seen in the cockpit's world (about the origin): Modern IAF's side views on
## other monitors draw the cockpit through their own eye (modern-iaf/flight/monitor_window.gd).
func eye(xf: Transform3D) -> Transform3D:
	return Transform3D(Basis(), -_world_rig.global_position) * xf


func _process(delta: float) -> void:
	var on := drawn()  # own_bc goes on a jet switch
	_quad.visible = on
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if on else SubViewport.UPDATE_DISABLED
	var main := get_viewport()
	_mask.visible = on and masks(main)
	var sharp: bool = SHARP and on and main.scaling_3d_scale < 1.0
	if sharp != _probe.visible:
		_probe.visible = sharp
		_quad.material_override.set_shader_parameter("probe", sharp)
		_settle = SETTLE
	# The layer follows the grey SETTLE frames later: a temporal upscaler's history of the corner is the grey's by then.
	_settle = maxi(_settle - 1, 0)
	_sharp.visible = sharp and _settle == 0
	if not on:
		return
	if sharp:
		_sharp_mat.set_shader_parameter("scale", main.scaling_3d_scale)
		var env: Environment = _env.environment if _env != null else null
		var bcs := Vector3.ONE
		if env != null and env.adjustment_enabled:
			bcs = Vector3(env.adjustment_brightness, env.adjustment_contrast, env.adjustment_saturation)
		if bcs != _bcs:
			_bcs = bcs
			_sharp_mat.set_shader_parameter("bcs", bcs)
			_sharp_mat.set_shader_parameter("exposure_lut", exposure_lut(bcs))
	viewport.size = Vector2i(main.get_visible_rect().size)
	# No upscaler and no TAA in the cockpit's picture: their output does not keep the picture's alpha, and an opaque
	# cockpit picture lays black over the whole world (the Mac's MetalFX, 2026-11-11; on Linux / Vulkan TAA alone,
	# FSR 1 alone and FSR 2 alike, 2026-11-12). Then the cockpit is drawn at full size with MSAA 4× and no FXAA: the
	# flight's own TAA, FXAA and upscaler apply to it in the composite (cockpit_composite.gdshader). Each value is set
	# only when it differs (a change rebuilds the viewport's buffers).
	var plain: bool = not main.use_taa and main.scaling_3d_mode == Viewport.SCALING_3D_MODE_BILINEAR
	plain = plain and main.scaling_3d_scale == 1.0
	var want := {
		"msaa_3d": main.msaa_3d if plain else Viewport.MSAA_4X,
		"screen_space_aa": main.screen_space_aa if plain else Viewport.SCREEN_SPACE_AA_DISABLED,
		"use_taa": false,
		"use_debanding": main.use_debanding,
		"scaling_3d_mode": Viewport.SCALING_3D_MODE_BILINEAR,
		"scaling_3d_scale": 1.0,
	}
	for p in want:
		if viewport.get(p) != want[p]:
			viewport.set(p, want[p])
	# The rig's attitude about the origin; the eye's place and turn in it as the flight camera's (head look, the ground
	# clamp), and its projection (cockpit.gd's frustum with its offset).
	rig.transform = Transform3D(_world_rig.global_basis, Vector3.ZERO)
	camera.transform = _world_camera.transform
	for p in ["projection", "fov", "size", "frustum_offset", "near", "far", "keep_aspect", "h_offset", "v_offset"]:
		camera.set(p, _world_camera.get(p))
	if _env != null:
		_sync_t += delta
		if _sync_t >= ENV_SYNC_S:
			_sync_t = 0.0
			_sync_env(_env.environment)
	if _world_sun != null:
		_sun.global_basis = _world_sun.global_basis
		_sun.visible = _world_sun.visible
		_sun.light_color = _world_sun.light_color
		_sun.light_energy = _world_sun.light_energy


## The cockpit world's environment follows the flight's `env` (the weather and the time of day change it): every
## stored property but ENV_OFF, its sky a copy whose radiance updates only when asked (Sky.PROCESS_MODE_INCREMENTAL).
func _sync_env(env: Environment) -> void:
	if env == null:
		return
	if viewport.world_3d.environment != _cockpit_env:
		viewport.world_3d.environment = _cockpit_env
	for prop in env.get_property_list():
		var n: String = prop.name
		# The fog's own values too: it is off here, and each change would render the sky's radiance again (Godot 4.8).
		if not (prop.usage & PROPERTY_USAGE_STORAGE) or n == "sky" or ENV_OFF.has(n) or n.begins_with("fog_"):
			continue
		var v = env.get(n)
		if _cockpit_env.get(n) != v:
			_cockpit_env.set(n, v)
	for n in ENV_OFF:
		_cockpit_env.set(n, ENV_OFF[n])
	if env.sky != null:
		_sky.sky_material = env.sky.sky_material
		_sky.radiance_size = env.sky.radiance_size
		_sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
		_cockpit_env.sky = _sky


## The pointer's moves reach the cockpit before the flight's GUI takes them (cockpit3d_controls.gd: the hover, a drag).
func _input(event: InputEvent) -> void:
	if _quad.visible and event is InputEventMouseMotion:
		viewport.push_input(event, true)
		if viewport.is_input_handled():
			get_viewport().set_input_as_handled()


## A click reaches the cockpit (cockpit3d.gd's screen buttons) as it reached it in the flight's world.
func _unhandled_input(event: InputEvent) -> void:
	if _quad.visible and event is InputEventMouseButton:
		viewport.push_input(event, true)
		if viewport.is_input_handled():
			get_viewport().set_input_as_handled()
