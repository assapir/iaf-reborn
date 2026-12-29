# The afterburner flame of one nozzle, drawn like the original's hardware path (FUN_004121e0,
# docs/aircraft.md §3): two nested 12-segment cones from the nozzle ring toward the tail (+Z),
# rebuilt every frame with fresh random length / tip / texture offset (the triangles: IafFx.afterburner), textured with
# afterburn.tga (opaque at the nozzle, fading at the tip). Nothing is drawn below level 75.
# Rendering is additive (a glow) — the original's blend state is not decoded (UNCERTAIN).
extends MeshInstance3D

const ShaderWarmup := preload("res://shared/util/shader_warmup.gd")

## Nozzle centre (model space, metres) and base radius |ΔY(EngineX, EngineX1)|.
var nozzle := Vector3.ZERO
var radius := 0.4
## Clump scale of the model (5.0): the fixed part of the flame length is 1.5·i scaled units.
var scale_factor := 5.0
## Render level 0..100 (FUN_005abc90: 75 + 12.5·afterburner stage, else RPM·0.74 ≤ 74).
var level := 0

const Img := preload("res://shared/util/img.gd")

var _mesh := ArrayMesh.new()
var _material: ShaderMaterial
var _plume := false
## Heat haze (Detailed effects, Preferences > Graphics > MORE): a refracting cone behind the nozzle, a sibling so it
## shows while the flame is off. null = the original look.
var haze: MeshInstance3D
## IAF_AI_CHECK=1 (tests): the old GDScript cones (tests/godot/ai_oracle.gd) beside IafFx.afterburner.
var _oracle = load("res://../tests/godot/ai_oracle.gd") if OS.get_environment("IAF_AI_CHECK") == "1" else null

## The flame: afterburn.tga (else a plain orange) added unshaded, both sides, no depth write; behind a Volumetric cloud
## by the light the cloud lets through (clouds_behind.gdshaderinc). The art goes round the cone (u wraps) and once along
## it (v ends at the tip), so u wraps by hand and the sampler clamps: with a repeating sampler the filter blends the
## nozzle's bright row into the tip's faint one, a small ring at each cone's tip. The gradients are the unwrapped UV's.
const FLAME_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
#include "res://shared/terrain/clouds_behind.gdshaderinc"
uniform sampler2D tex : source_color, filter_linear_mipmap, repeat_disable, hint_default_white;
uniform vec4 albedo : source_color = vec4(1.0);
void fragment() {
	vec4 c = textureGrad(tex, vec2(fract(UV.x), UV.y), dFdx(UV), dFdy(UV)) * albedo;
	ALBEDO = c.rgb;
	ALPHA = c.a * clouds_through(SCREEN_UV, VIEWPORT_SIZE, length(VERTEX));
}
"""

## Modern IAF's flame (ours; the 1998 game keeps its cones): a pale translucent plume PLUME_R nozzle radii long with a
## row of shock diamonds along its axis, closer together toward the tail, summed along each ray through its cylinder so
## it holds from every side. The lengths, the spacing and the colours follow photographs of an F-16I's take-off.
const PLUME_R := 31.0
## The scene's light (lux; terrain_view.gd sets it; -1: none, as at dusk): the flame's own light is the same all day,
## so in the sun it is a faint one: DAY_GAIN of its brightness at dusk (on photographs of F-16, F-15 and F-35 take-offs
## and passes in the sun: hardly more than the diamonds shows).
static var scene_lux := -1.0
const DAY_GAIN := 0.28
const DAY_REACH := 0.3  # and this share of its length shows
const DUSK_LUX := 400.0
const SUN_LUX := 40000.0
const PLUME_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_front, shadows_disabled, fog_disabled;
#include "res://shared/terrain/clouds_behind.gdshaderinc"
const float LONG = 31.0;  // PLUME_R
const float WIDE = 1.3;  // the cylinder's radius; all in nozzle radii, z aft from the nozzle
const int STEPS = 32;
uniform float len = 1.0;  // the plume's length, a share of the whole
uniform float reach = 1.0;  // the share of it that shows (the faint tail is lost in daylight)
uniform float gain = 1.0;
uniform vec3 body : source_color = vec3(0.65, 0.51, 0.59);
uniform vec3 rim : source_color = vec3(0.57, 0.47, 0.82);
uniform vec3 mouth : source_color = vec3(1.0, 0.6, 0.35);  // the orange just behind the nozzle
uniform vec3 shock : source_color = vec3(1.0, 0.62, 0.5);
varying vec3 at;
varying flat vec3 eye;
void vertex() {
	at = VERTEX;
	eye = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
}
vec3 glow_at(vec3 p) {
	float z = p.z / len;
	float wide = mix(0.94, 0.7, smoothstep(5.0, 22.0, z));
	float r = length(p.xy) / wide;
	float soft = mix(0.05, 0.45, smoothstep(3.0, 18.0, z));
	float inside = 1.0 - smoothstep(1.0 - soft, 1.0 + soft * 0.4, r);
	float fade = 1.0 - smoothstep(12.0 * reach, 30.0 * reach, z);
	vec3 c = body * inside + rim * 3.0 * inside * smoothstep(0.7, 0.97, r) * (1.0 - smoothstep(4.0, 16.0, z));
	c += mouth * inside * exp(-z * 0.8);
	// The diamonds: the n-th at 1.17 + 2.17 n - 0.0585 n^2 radii (a flame seen from the side), n from z.
	float n = (2.17 - sqrt(max(4.709 - 0.234 * (z - 1.17), 0.0))) / 0.117;
	float d = (n - round(n)) * (2.17 - 0.117 * n);  // from the nearest one, in radii
	float at_axis = 1.0 - smoothstep(0.1, 0.8, r + abs(d) * 0.3);
	c += shock * 5.5 * at_axis * exp(-d * d / 0.03) * step(-0.4, n) * exp(-max(n, 0.0) * 0.16);
	return c * fade * fade;
}
void fragment() {
	vec3 dir = normalize(at - eye);
	// The ray's way through the cylinder: this fragment is where it leaves.
	float a = max(dot(dir.xy, dir.xy), 1e-6);
	float b = dot(eye.xy, dir.xy);
	float h = max(b * b - a * (dot(eye.xy, eye.xy) - WIDE * WIDE), 0.0);
	float t0 = (-b - sqrt(h)) / a;
	float t1 = length(at - eye);
	float ends = dir.z > 0.0 ? -eye.z / dir.z : (dir.z < 0.0 ? (LONG - eye.z) / dir.z : 0.0);
	t0 = clamp(max(t0, ends), 0.0, t1);
	float dt = (t1 - t0) / float(STEPS);
	vec3 sum = vec3(0.0);
	for (int i = 0; i < STEPS; i++) {
		sum += glow_at(eye + dir * (t0 + (float(i) + 0.5) * dt));
	}
	// Seen along its axis the plume's own gas hides what lies deeper: no brighter than two of its widths.
	ALBEDO = sum * min(dt, 4.0 / float(STEPS)) * 0.33 * gain;
	ALPHA = clouds_through(SCREEN_UV, VIEWPORT_SIZE, length(VERTEX));
}
"""

const HAZE_SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform sampler2D screen : hint_screen_texture, filter_linear_mipmap;
uniform sampler2D depth : hint_depth_texture, filter_nearest;
uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
uniform float strength = 0.0;
varying float along;
varying vec3 axis;
void vertex() {
	// The cylinder's local Y (-0.5 at the nozzle, +0.5 at the far end): `along` runs 0 -> 1 from the nozzle.
	along = VERTEX.y + 0.5;
	axis = normalize((MODELVIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
}
// The opaque scene's distance (m) along the view at screen point `uv`.
float view_depth(vec2 uv, mat4 inv_projection) {
	vec4 v = inv_projection * vec4(uv * 2.0 - 1.0, textureLod(depth, uv, 0.0).r, 1.0);
	return -v.z / v.w;
}
void fragment() {
	// Strongest across the middle of the cone as seen, fading along it.
	// Seen from the side, the middle of the cone (facing the eye) shimmers and its silhouette fades; seen along
	// the axis (from behind) the whole cone shimmers.
	float side_on = 1.0 - abs(dot(axis, normalize(VIEW)));
	float facing = mix(1.0, abs(dot(normalize(NORMAL), normalize(VIEW))), side_on);
	vec2 n = vec2(texture(noise, vec2(UV.x * 2.0, along * 1.5 - TIME * 2.2)).r,
		texture(noise, vec2(UV.x * 2.0 + 0.5, along * 1.5 - TIME * 1.7)).g) - 0.5;
	float k = strength * smoothstep(0.0, 0.08, along) * (1.0 - along) * facing * facing;
	// The bent ray never reaches past the jet's own body: a sample farther away than the pixel's own (the town or the
	// sky beside the body) would show through the body, so there the pixel's own colour is kept. Seen from far behind
	// the jet is a few times the bend's width, and the whole body looked see-through.
	vec2 bent = SCREEN_UV + n * 0.006 * k;
	if (view_depth(bent, INV_PROJECTION_MATRIX) > view_depth(SCREEN_UV, INV_PROJECTION_MATRIX) + 0.5) {
		bent = SCREEN_UV;
	}
	ALBEDO = textureLod(screen, bent, 0.0).rgb;
	// The screen copy holds the opaque scene only: blend it in no further than the shimmer needs.
	ALPHA = clamp(k * 0.8, 0.0, 0.8);
}
"""

## afterburn.tga (Modern IAF: its own, Settings.effect_art), read once for every flame (decoded ahead by prefetch()).
static var _tex: Texture2D
static var _flame_shader: Shader


static func _path() -> String:
	return Settings.effect_art("planes/afterburn.png")


## The flame's art decoded on a worker thread ahead of the flight (terrain_preload.gd).
static func prefetch() -> void:
	if _tex == null:
		Img.prefetch(_path())


func _init() -> void:
	_plume = not Settings.original_art()
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if _flame_shader == null:
		_flame_shader = ShaderWarmup.shader(PLUME_SHADER if _plume else FLAME_SHADER)
	_material = ShaderMaterial.new()
	_material.shader = _flame_shader
	mesh = _mesh
	if _plume:
		var tube := CylinderMesh.new()
		tube.top_radius = 1.3
		tube.bottom_radius = 1.3
		tube.height = PLUME_R
		tube.radial_segments = 24
		(
			_mesh
			. add_surface_from_arrays(
				Mesh.PRIMITIVE_TRIANGLES,
				_aft(tube.get_mesh_arrays()),
			)
		)
		_mesh.surface_set_material(0, _material)
		visible = false  # until its first frame says it is lit
		set_meta("plume", true)  # no part of the jet's body: Gltf.model_aabb and the wreck's pieces leave it out
	if _tex == null and not _plume:
		_tex = Img.load_texture(_path())
	if _tex != null:
		_material.set_shader_parameter("tex", _tex)
	else:
		_material.set_shader_parameter("albedo", Color(1.0, 0.75, 0.45, 0.6))

	if Settings.particle_effects:
		haze = MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 2.2
		cyl.bottom_radius = 1.0
		cyl.height = 1.0
		cyl.cap_top = false
		cyl.cap_bottom = false
		cyl.radial_segments = 16
		var sm := ShaderMaterial.new()
		sm.shader = ShaderWarmup.shader(HAZE_SHADER)
		sm.render_priority = -1  # before the flame: the haze bends what is behind it, the flame glows on top
		sm.set_shader_parameter("noise", preload("res://shared/mission/gpu_fx.gd").noise_texture())
		cyl.material = sm
		haze.mesh = cyl
		haze.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## A cylinder's arrays turned from its own axis (Y, about its middle) to aft (+Z) of the nozzle.
static func _aft(arrays: Array) -> Array:
	var turn := Transform3D(Basis(Vector3.RIGHT, PI / 2.0), Vector3(0, 0, PLUME_R * 0.5))
	arrays[Mesh.ARRAY_VERTEX] = turn * (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array)
	return arrays


func _ready() -> void:
	if _plume:
		transform = Transform3D(Basis.from_scale(Vector3.ONE * radius), nozzle)
	if haze != null:
		# Along +Z from the nozzle: radius r at the nozzle widening to 2.2 r, 8 r long.
		var length := radius * 8.0
		haze.transform = Transform3D(
			Basis(Vector3.RIGHT, PI / 2.0) * Basis.from_scale(Vector3(radius, length, radius)),
			nozzle + Vector3(0, 0, length * 0.5)
		)
		get_parent().add_child.call_deferred(haze)


## True while a flame is drawn (level > 74, 'J' in FUN_004121e0).
func lit() -> bool:
	return level > 74


func _process(_delta: float) -> void:
	rebuild()


## The day's share of the scene's light: 0 from sunset on, 1 in the sun.
static func _daylight() -> float:
	return smoothstep(log(DUSK_LUX), log(SUN_LUX), log(maxf(scene_lux, 1.0)))


## One frame of the flame (fresh random numbers, as the original draws it every frame).
func rebuild() -> void:
	if haze != null:
		# Idle engines shimmer faintly, military power more, the afterburner most.
		var lv := clampi(level, 0, 100)
		haze.visible = lv > 30
		haze.get_active_material(0).set_shader_parameter("strength", lv / 100.0 * (1.6 if lv > 74 else 1.0))
	visible = lit()
	if _plume:
		var k := (level - 75) / 25.0  # the stage: 0.5 the first, 1 full
		var day := _daylight()
		_material.set_shader_parameter("len", (0.35 + 0.65 * k) * randf_range(0.98, 1.02))
		_material.set_shader_parameter("reach", lerpf(1.0, DAY_REACH, day))
		_material.set_shader_parameter("gain", (0.5 + 0.5 * k) * lerpf(1.0, DAY_GAIN, day) * randf_range(0.92, 1.08))
		return
	_mesh.clear_surfaces()
	if not visible:
		return
	var j := (randi() % 21 - 10) * 0.01
	var u0 := PackedFloat64Array([randf(), randf()])  # each cone's texture offset
	var tri: Array = IafFx.afterburner(nozzle, radius, scale_factor, level, j, u0)
	if _oracle != null:
		_oracle.check_flame(self, j, u0, tri)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = tri[0]
	arrays[Mesh.ARRAY_TEX_UV] = tri[1]
	_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_mesh.surface_set_material(0, _material)
