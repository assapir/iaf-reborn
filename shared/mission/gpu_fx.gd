# Detailed effects (Preferences > Graphics > MORE "Particle effects: Detailed", docs/rendering.md §6): GPU particles for
# the puffs of damage_effects.gd and the contrails; the missile trails of trails.gd go to missile_fx.gd (smoke ribbons,
# motor flames). The callers decide what spawns, when and for how long, by the original's rules; this node only draws
# each spawn as GPU particles.
# Three pools (GPUParticles3D, emitted one particle at a time with emit_particle):
#   smoke  alpha-blended, lit by the sun, soft against the ground;
#   fire   additive, a temperature ramp that cools with age;
#   sparks additive streaks stretched along their velocity, falling.
# The textures are generated at run time (FastNoiseLite).
extends Node3D

const ShaderWarmup := preload("res://shared/util/shader_warmup.gd")

## Particles emitted, per pool (for tests).
var emitted := {"smoke": 0, "spray": 0, "fire": 0, "sparks": 0, "debris": 0, "embers": 0}

var _smoke: GPUParticles3D
var _fire: GPUParticles3D
## A water hit's thrown water (Modern IAF, `water_hit`), falling at g.
var _spray: GPUParticles3D
var _sparks: GPUParticles3D
var _debris: GPUParticles3D
## An intercept's burning pieces (Modern IAF, `embers`): the sparks' streaks, at least EMBER_PX wide, falling at g.
var _embers: GPUParticles3D
var _sun: DirectionalLight3D
var _rng := RandomNumberGenerator.new()
## Contrail emitters: owner -> last emitted position.
var _contrail_last := {}
## The pools a move retired (move_origin): their live particles, moved with the origin until they are freed.
var _retired: Array[GPUParticles3D] = []
## The particle clock (s): advances with the game's frame time, so it stops with the pause and follows time compression.
var _now := 0.0
var _mats: Array = []
## Wingtip / LEX streamers and vapour (vapour_fx.gd), fed by `contrail`.
var vapour: Node3D
## The missile / rocket smoke ribbons and motor flames (missile_fx.gd).
var missiles: Node3D

const FLAGS := (
	GPUParticles3D.EMIT_FLAG_POSITION
	| GPUParticles3D.EMIT_FLAG_ROTATION_SCALE
	| GPUParticles3D.EMIT_FLAG_COLOR
	| GPUParticles3D.EMIT_FLAG_CUSTOM
)
## The longest particle: a smoke-column puff at VISUAL EFFECTS 3 lives 36 s.
const MAX_LIFE := 40.0
## Contrails form above this altitude (m): the Schmidt-Appleman limit of a warm (ISA + 10 °C) atmosphere.
const CONTRAIL_ALT := 9000.0
const CONTRAIL_LIFE := 6.0
## An intercept's embers at least this many pixels wide (inferred: a far burst's shower reads as points of fire).
const EMBER_PX := 3.0
## The embers' streak: EMBER_STREAK_S of their travel long (the eye's persistence on a falling burning piece; the
## photographs' "arcs of falling debris", campaign-plan.md §16.3), EMBER_GAIN bright, so they bloom at night.
const EMBER_STREAK_S := 1.0
const EMBER_GAIN := 4.0

## The pools only hold the particles and free them at the end of their life; the motion is a closed form of the
## age (`now` − birth) in the draw shader, so every particle follows its spawn exactly, whatever the frame rate.
const PROCESS := """
shader_type particles;
render_mode disable_velocity, disable_force;
uniform float now;
void process() {
	if (now - CUSTOM.w > CUSTOM.z) { ACTIVE = false; }
}
"""

## Per particle: TRANSFORM origin = spawn position, TRANSFORM x column = velocity (m/s), COLOR = (grey, start delay s,
## drag 1/s, opacity), CUSTOM = (width at birth, width at death, life s, birth time s on the `now` clock).
const MOTION := """
uniform float now;
uniform float gravity = 0.0;
uniform vec3 wind = vec3(0.0);
varying float v_f;
varying float v_age;
float hash(float n) { return fract(sin(n * 12.9898) * 43758.5453); }
// World position and velocity at `age`: drag k slows the velocity as e^(-kt); gravity pulls along -Y; the air
// mass carries it with the wind (Better physics `wind`, zero: the original).
vec3 motion(vec3 p0, vec3 v0, float k, float age, out vec3 vel) {
	float e = exp(-k * age);
	float tau = k > 0.0 ? (1.0 - e) / k : age;
	vel = v0 * e - vec3(0.0, gravity * age, 0.0) + wind;
	return p0 + v0 * tau - vec3(0.0, 0.5 * gravity * age * age, 0.0) + wind * age;
}
"""

## Billboards: the quad faces the camera, turned by a per-particle angle, built in view space (POSITION).
const VERTEX := (
	MOTION
	+ """
varying float v_seed;
varying vec2 v_local;
varying float v_w;
varying float v_z;
varying vec3 v_view;
void vertex() {
	float age = max(now - INSTANCE_CUSTOM.w, 0.0);
	v_age = age;
	v_f = clamp(age / max(INSTANCE_CUSTOM.z, 1e-3), 0.0, 1.0);
	// Bursts (drag > 0) expand fast and slow down; the original's puffs grow linearly; hidden before the delay.
	float g = COLOR.b > 0.0 ? 1.0 - pow(1.0 - v_f, 3.0) : v_f;
	v_w = age < COLOR.g ? 0.0 : mix(INSTANCE_CUSTOM.x, INSTANCE_CUSTOM.y, g);
	vec3 vel;
	vec3 c = (VIEW_MATRIX * vec4(motion(MODEL_MATRIX[3].xyz, MODEL_MATRIX[0].xyz, COLOR.b, age, vel), 1.0)).xyz;
	v_seed = hash(float(INSTANCE_ID) + 0.37);
	vec2 l = UV * 2.0 - 1.0;
	v_local = l;
	float a = v_seed * 6.2832 + age * (v_seed - 0.5) * 0.6;
	vec2 q = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * vec2(l.x, -l.y);
	// Stretched along its way (Modern IAF's fireball, `fireball`): MODEL_MATRIX[2].x widths more per m/s of its speed
	// now (up to 3 more), the front kept where it is: a tongue of fire that rounds out as the drag slows it.
	float k = 1.0 + min(MODEL_MATRIX[2].x * length(vel), 3.0);
	vec2 dv = (mat3(VIEW_MATRIX) * vel).xy;
	if (k > 1.001 && length(dv) > 1e-3) {
		vec2 ax = normalize(dv);
		q = vec2(-ax.y, ax.x) * l.x + ax * (-l.y * k + 1.0 - k);
	}
	vec3 v = c + vec3(q, 0.0) * 0.5 * v_w;
	v_z = v.z;
	v_view = v;
	POSITION = PROJECTION_MATRIX * vec4(v, 1.0);
}
"""
)

## Soft edge where the billboard meets the scene (linear depth difference over a share of the width). Behind a
## Clouds Volumetric cloud the billboard shows only by the light the cloud lets through (clouds_behind.gdshaderinc,
## the smoke's colour by clouds_mix, the fire's light by clouds_through; v_view: the point in view space).
const SOFT := """
#include "res://shared/terrain/clouds_behind.gdshaderinc"
float soft(vec2 suv, float vz, float d, mat4 inv_proj, sampler2D dt) {
	float z = texture(dt, suv).r;
	vec4 p = inv_proj * vec4(suv * 2.0 - 1.0, z, 1.0);
	float scene = -p.z / p.w;
	return clamp((scene + vz) / max(d, 0.5), 0.0, 1.0);
}
"""

## Modern IAF: the light on level ground (the sun's height × its luminance) under which the smoke is drawn for a low
## light (`low`): the sun about 20° up.
const LOW_LIGHT := 0.35
const SMOKE_SHADER := (
	"""
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform vec3 sun_dir = vec3(0.3, 0.8, 0.5);
uniform vec3 sun_col : source_color = vec3(1.0);
uniform vec3 ambient : source_color = vec3(0.45, 0.5, 0.58);
// A bomb's dust (`bomb_hit`): grey + 2 in COLOR.r draws the grey in this colour.
uniform vec3 dust : source_color = vec3(0.62, 0.58, 0.52);
// Modern IAF: smooth billows. The 1998 game's second noise (G) is ridged: its crests show as pale veins on a puff
// seen from near.
uniform bool modern = false;
// Modern IAF: how far the daylight is gone (0 by day, 1 at night). In a low light even shading shows each puff as a
// ball: there the puffs' edges tear and their shading breaks up.
uniform float low = 0.0;
"""
	+ VERTEX
	+ SOFT
	+ """
#include "res://shared/terrain/heat.gdshaderinc"
void fragment() {
	float r = length(v_local);
	vec2 o = vec2(v_seed * 7.1, v_seed * 3.3);
	float n1 = texture(noise, v_local * 0.32 + o + vec2(0.0, -v_f * 0.15)).r;
	float n2 = modern
		? texture(noise, v_local * 1.3 + o.yx + vec2(v_f * 0.1, 0.0)).r
		: texture(noise, v_local * 0.8 + o.yx + vec2(v_f * 0.1, 0.0)).g;
	float n = n1 * 0.65 + n2 * 0.35;
	float shape = smoothstep(1.05, 0.5 - 0.4 * low, r + (0.5 - n) * (0.45 + 1.15 * low));
	if (shape <= 0.0) { discard; }
	// A sphere's normal from the billboard position, bumped by the noise: sunlit side and self-shadowed core.
	vec3 nv = normalize(vec3(v_local.x, -v_local.y, sqrt(max(1.0 - r * r, 0.0)) + 0.3)
		+ vec3(n2 - 0.5, n1 - 0.5, 0.0) * (0.9 + 2.1 * low));
	vec3 nw = (INV_VIEW_MATRIX * vec4(nv, 0.0)).xyz;
	float lit = clamp(dot(nw, normalize(sun_dir)) * 0.6 + 0.45, 0.0, 1.0);
	vec3 grey = COLOR.r > 1.5 ? (COLOR.r - 2.0) * dust : vec3(COLOR.r);
	vec3 col = grey * (ambient * (1.0 - 0.6 * low) + sun_col * lit * 0.85) * (0.75 + 0.5 * n);
	float fade = smoothstep(0.0, 0.06, v_f) * (1.0 - v_f * v_f);
	float a = shape * fade * COLOR.a
		* soft(SCREEN_UV, v_z, v_w * 0.25, INV_PROJECTION_MATRIX, depth_tex);
	ALBEDO = clouds_mix(SCREEN_UV, VIEWPORT_SIZE, length(v_view), col);
	ALPHA = clamp(a, 0.0, 1.0);
	if (ir_camera(CAMERA_VISIBLE_LAYERS)) {
		// An infrared camera sees through smoke, less through a bomb's thrown earth (docs/rendering.md section 8.4).
		ALBEDO = vec3(0.5, 0.55, 0.0);
		ALPHA *= COLOR.r > 1.5 ? 0.3 : 0.08;
	}
}
"""
)

## A water hit's spray (`water_hit`): ragged white shreds, evenly lit (the light goes through thrown water).
const SPRAY_SHADER := (
	"""
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform vec3 sun_col : source_color = vec3(1.0);
"""
	+ VERTEX
	+ SOFT
	+ """
void fragment() {
	float r = length(v_local);
	vec2 o = vec2(v_seed * 7.1, v_seed * 3.3);
	float n = texture(noise, v_local * 0.5 + o).r * 0.55 + texture(noise, v_local * 1.5 + o.yx).g * 0.45;
	float shape = smoothstep(0.9, 0.15, r + (0.5 - n) * 1.6);
	if (shape <= 0.0) { discard; }
	vec3 col = COLOR.r * (vec3(0.42, 0.45, 0.48) + sun_col * 0.42) * (0.8 + 0.4 * n);
	float a = shape * smoothstep(0.0, 0.05, v_f) * (1.0 - v_f * v_f) * COLOR.a
		* soft(SCREEN_UV, v_z, v_w * 0.25, INV_PROJECTION_MATRIX, depth_tex);
	ALBEDO = clouds_mix(SCREEN_UV, VIEWPORT_SIZE, length(v_view), col);
	ALPHA = clamp(a, 0.0, 1.0);
}
"""
)
## The spray drawn stretched along its way, widths per m/s (VERTEX).
const SPRAY_STRETCH := 0.06

const FIRE_SHADER := (
	"""
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
"""
	+ VERTEX
	+ SOFT
	+ """
vec3 ramp(float t) {
	vec3 c = mix(vec3(0.25, 0.03, 0.0), vec3(0.95, 0.28, 0.03), smoothstep(0.0, 0.35, t));
	c = mix(c, vec3(1.0, 0.62, 0.18), smoothstep(0.35, 0.7, t));
	return mix(c, vec3(1.0, 0.95, 0.75), smoothstep(0.7, 1.0, t));
}
void fragment() {
	float r = length(v_local);
	vec2 o = vec2(v_seed * 5.3, v_seed * 9.7);
	float n = texture(noise, v_local * 0.45 + o + vec2(0.0, -v_f * 0.3)).r * 0.6
		+ texture(noise, v_local * 1.1 + o.yx).g * 0.4;
	float shape = smoothstep(0.95, 0.35, r + (0.5 - n) * 1.3);
	if (shape <= 0.0) { discard; }
	float heat = clamp((1.0 - v_f * 1.25) * (0.15 + n * 1.25) * (1.25 - r * 0.9) * COLOR.r, 0.0, 1.0);
	float a = shape * smoothstep(0.0, 0.05, v_f) * pow(1.0 - v_f, 1.4) * COLOR.a
		* soft(SCREEN_UV, v_z, v_w * 0.2, INV_PROJECTION_MATRIX, depth_tex)
		* clouds_through(SCREEN_UV, VIEWPORT_SIZE, length(v_view));
	ALBEDO = ramp(heat) * a * (0.35 + heat);
	ALPHA = 1.0;
}
"""
)

const SPARK_SHADER := (
	"""
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
"""
	+ MOTION
	+ """
#include "res://shared/terrain/clouds_behind.gdshaderinc"
varying vec2 v_local;
varying vec3 v_view;
// At least this many pixels wide (an intercept's embers, seen from km away; 0: their own width); `px_m`: metres per
// pixel at 1 m (missile_fx.gd px_per_m).
uniform float min_px = 0.0;
uniform float px_m = 0.0;
// The streak's length in seconds of travel and its brightness (an intercept's embers: EMBER_STREAK_S, EMBER_GAIN).
uniform float streak_s = 0.08;
uniform float gain = 1.0;
void vertex() {
	// A streak along the velocity (streak_s of travel, at least as long as wide), facing the camera.
	float age = max(now - INSTANCE_CUSTOM.w, 0.0);
	v_f = clamp(age / max(INSTANCE_CUSTOM.z, 1e-3), 0.0, 1.0);
	float w = mix(INSTANCE_CUSTOM.x, INSTANCE_CUSTOM.y, v_f);
	vec3 vel;
	vec3 c = (VIEW_MATRIX * vec4(motion(MODEL_MATRIX[3].xyz, MODEL_MATRIX[0].xyz, COLOR.b, age, vel), 1.0)).xyz;
	w = max(w, min_px * max(-c.z, 0.0) * px_m);
	vec3 along = length(vel) > 1e-3 ? normalize(vel) : vec3(0.0, 1.0, 0.0);
	vec3 ax = mat3(VIEW_MATRIX) * along * max(length(vel) * streak_s, w);
	vec3 side = cross(ax, c);
	side = length(side) > 1e-6 ? normalize(side) : vec3(1.0, 0.0, 0.0);
	vec2 l = UV * 2.0 - 1.0;
	v_local = l;
	vec3 v = c + side * l.x * 0.5 * w - ax * (l.y * 0.5 + 0.5);
	v_view = v;
	POSITION = PROJECTION_MATRIX * vec4(v, 1.0);
}
// An intercept's embers: a thin soft streak, brightest at its head, fading to its tail (their own pool only).
uniform bool ember = false;
void fragment() {
	float along = v_local.y * 0.5 + 0.5;
	float a = (ember ? exp(-4.0 * v_local.x * v_local.x) * (1.0 - along) * (1.0 - along) * (1.0 - v_f * v_f)
		: (1.0 - abs(v_local.x)) * (1.0 - along * 0.8) * (1.0 - v_f)) * COLOR.a
		* clouds_through(SCREEN_UV, VIEWPORT_SIZE, length(v_view));
	vec3 c = mix(vec3(1.0, 0.95, 0.7), vec3(1.0, 0.35, 0.05), v_f);
	ALBEDO = c * clamp(a, 0.0, 1.0) * 2.0 * gain;
	ALPHA = 1.0;
}
"""
)

## A bomb's thrown earth and stones (`bomb_hit`): the sparks' streaks (their vertex), opaque and dark, falling at g.
const DEBRIS_FRAGMENT := """
void fragment() {
	float a = (1.0 - abs(v_local.x) * abs(v_local.x)) * (1.0 - smoothstep(0.85, 1.0, v_f)) * COLOR.a
		* clouds_through(SCREEN_UV, VIEWPORT_SIZE, length(v_view));
	ALBEDO = vec3(0.16, 0.13, 0.10) * COLOR.r;
	ALPHA = clamp(a, 0.0, 1.0);
}
"""

static var _noise_tex: Texture2D
## The air mass in scene m/s (Better physics `wind`, terrain_view.gd `apply_wind`): smoke, fire, trails and chaff
## drift with it; zero is the original.
static var wind := Vector3.ZERO


## The trails' and the condensation's nodes first (the loading's warm-up draws theirs at once), then the pools, a frame
## each: each makes its shaders and its particle buffers, and on a first start the five at once took 1.3 s of the
## flight's loading frame on the Iris Xe laptop (docs/rendering.md §1.6). All within the flight's loading, which runs
## no effect; an effect asked before makes the rest at once (_emit).
func _ready() -> void:
	_sun = get_viewport().find_child("Sun", true, false) as DirectionalLight3D
	vapour = preload("res://shared/mission/vapour_fx.gd").new()
	add_child(vapour)
	missiles = preload("res://shared/mission/missile_fx.gd").new()
	add_child(missiles)
	for k in POOLS:
		await get_tree().process_frame
		if not is_inside_tree():
			return
		_make_pool(k)


const POOLS: Array[StringName] = [&"_smoke", &"_spray", &"_fire", &"_sparks", &"_debris", &"_embers"]


## Makes the pool `k` (a POOLS name) unless it is made.
func _make_pool(k: StringName) -> void:
	if get(k) != null:
		return
	match k:
		&"_smoke":  # Modern IAF lays its narrower trail puffs closer (damage_effects.gd SMOKE_M): twice the particles
			_smoke = _pool(16384 if Settings.original_art() else 32768, SMOKE_SHADER, 0.0, true)
			_smoke.draw_pass_1.material.set_shader_parameter("modern", not Settings.original_art())
			if not Settings.original_art():
				_smoke.fixed_fps = 0  # a puff shows in the frame it is laid: at 30 steps a second a jet's trail lags 15 m
		&"_spray":
			if not Settings.original_art():
				_spray = _pool(2048, SPRAY_SHADER, 9.8, true)
		&"_fire":
			_fire = _pool(4096, FIRE_SHADER, -3.0, false)
		&"_sparks":
			_sparks = _pool(4096, SPARK_SHADER, 15.0, false)
		&"_debris":
			var streak := SPARK_SHADER.substr(0, SPARK_SHADER.find("void fragment()")).replace("blend_add", "blend_mix")
			_debris = _pool(2048, streak + DEBRIS_FRAGMENT, 9.8, false)
		&"_embers":
			_embers = _pool(2048, SPARK_SHADER, 9.8, false)
			_embers.draw_pass_1.material.set_shader_parameter("min_px", EMBER_PX)
			_embers.draw_pass_1.material.set_shader_parameter("streak_s", EMBER_STREAK_S)
			_embers.draw_pass_1.material.set_shader_parameter("gain", EMBER_GAIN)
			_embers.draw_pass_1.material.set_shader_parameter("ember", true)


## The scene frame's origin moved by `s` (terrain_view.gd `_move_origin`): a pool's particles live on the GPU in its
## frame, so each pool is moved by −s with its live particles and freed after their longest life, and a twin of it
## at the scene's origin takes the new ones; the contrails' last points less `s`.
func move_origin(s: Vector3) -> void:
	for old in _retired:
		old.position -= s
	for k in POOLS:
		var old: GPUParticles3D = get(k)
		if old == null:
			continue  # not made yet (_ready)
		var twin := old.duplicate() as GPUParticles3D
		twin.position = Vector3.ZERO
		add_child.call_deferred(twin)  # a move may come while the scene sets up its children (a far start)
		set(k, twin)
		old.position -= s
		_retired.append(old)
		# Sim time: a pause freezes the particles and this timer alike.
		get_tree().create_timer(old.lifetime, false).timeout.connect(
			func():
				_retired.erase(old)
				old.queue_free()
		)
	for key in _contrail_last:
		_contrail_last[key] -= s


func _pool(amount: int, draw: String, gravity: float, sorted: bool) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = MAX_LIFE
	# Not emitting: free slots take the emit_particle requests at once (the sub-emitter path).
	p.emitting = false
	p.local_coords = true  # the scene frame (this node's): the floating origin moves the particles with it
	p.visibility_aabb = AABB(Vector3.ONE * -1e6, Vector3.ONE * 2e6)
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if sorted:
		p.draw_order = GPUParticles3D.DRAW_ORDER_VIEW_DEPTH
	var pm := ShaderMaterial.new()
	pm.shader = ShaderWarmup.shader(PROCESS)
	p.process_material = pm
	var dm := ShaderMaterial.new()
	dm.shader = ShaderWarmup.shader(draw)
	dm.set_shader_parameter("noise", noise_texture())
	dm.set_shader_parameter("gravity", gravity)
	_mats.append_array([pm, dm])
	# Fire and sparks after the smoke: they glow through it.
	dm.render_priority = 0 if sorted else 1
	var q := QuadMesh.new()
	q.material = dm
	p.draw_pass_1 = q
	add_child(p)
	return p


## Two tileable noise octaves in R and G (FastNoiseLite fractal simplex), generated once.
static func noise_texture() -> Texture2D:
	if _noise_tex != null:
		return _noise_tex
	var n := FastNoiseLite.new()
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.fractal_type = FastNoiseLite.FRACTAL_FBM
	n.fractal_octaves = 5
	n.frequency = 0.012
	var a := n.get_seamless_image(256, 256)
	n.seed = 7
	n.frequency = 0.03
	n.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	var b := n.get_seamless_image(256, 256)
	var img := Image.create(256, 256, false, Image.FORMAT_RGBA8)
	for y in 256:
		for x in 256:
			img.set_pixel(x, y, Color(a.get_pixel(x, y).r, b.get_pixel(x, y).r, 0.0, 1.0))
	img.generate_mipmaps()
	_noise_tex = ImageTexture.create_from_image(img)
	return _noise_tex


func _process(delta: float) -> void:
	if _embers == null:
		for k in POOLS:  # a frame's process before _ready made the pools (a scene without the flight's loading)
			_make_pool(k)
	_now += delta
	if not Settings.original_art():  # the embers are Modern IAF's intercepts only
		_embers.draw_pass_1.material.set_shader_parameter("px_m", missiles.px_per_m(get_viewport()))
	for m in _mats:
		m.set_shader_parameter("now", _now)
		m.set_shader_parameter("wind", wind)
	if _sun != null and is_instance_valid(_sun):
		var light := _sun.light_color * minf(_sun.light_energy, 1.5)
		var high := _sun.global_basis.z.y * minf(light.get_luminance(), 1.0)
		for p in [_smoke, _spray]:
			if p != null:
				var m: ShaderMaterial = p.draw_pass_1.material
				m.set_shader_parameter("sun_dir", _sun.global_basis.z)
				m.set_shader_parameter("sun_col", light)
				if p == _smoke and not Settings.original_art():
					m.set_shader_parameter("low", 1.0 - smoothstep(0.1, LOW_LIGHT, high))


func _emit(
	pool: GPUParticles3D,
	key: String,
	pos: Vector3,
	vel: Vector3,
	life: float,
	w0: float,
	w1: float,
	grey: float,
	delay: float,
	drag: float,
	alpha: float,
	stretch := 0.0,
	aged := 0.0
) -> void:
	if pool == null:  # asked while _ready makes the pools: the rest now
		for k in POOLS:
			_make_pool(k)
		pool = get("_" + key)
	# `stretch`: drawn stretched along its way, this many widths more per m/s of its speed (the z column, VERTEX).
	pool.emit_particle(
		Transform3D(Basis(vel, Vector3.UP, Vector3(stretch, 0.0, 1.0)), pos),
		Vector3.ZERO,
		Color(grey, delay, drag, alpha),
		Color(w0, w1, life, _now - aged),
		FLAGS
	)
	emitted[key] += 1


func _rand_dir() -> Vector3:
	return Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1), _rng.randf_range(-1, 1)).limit_length(1.0)


## One puff of damage_effects.gd (its position, velocity, life, widths at birth / death, grey 0..255, fire, delay).
## A smoke puff is one smoke particle. A fire puff is a burst inside the same spot and life (every particle of it
## ends by the puff's end): rolling fire balls, sparks, and dark smoke rising from the fire as it cools.
## `aged`: a smoke puff born this long ago (s).
func puff(
	pos: Vector3, vel: Vector3, life: float, w0: float, w1: float, grey: int, fire: bool, delay: float, aged := 0.0
) -> void:
	if not fire:
		_emit(_smoke, "smoke", pos, vel, life, w0, w1, grey / 255.0, delay, 0.0, 0.9, 0.0, aged)
		return
	var w := w0  # the sprite's full width; its fire fills about the middle half
	var r := w * 0.16
	# Small fires (burning pieces, cluster bomblets: 0.15 of the fireball) get half the particles.
	var k := 1 if w > 100.0 else 2
	for i in 22 / k:
		var d := _rand_dir()
		d.y = absf(d.y) * 1.3
		_emit(
			_fire,
			"fire",
			pos + d * r * 0.5,
			d * r * 3.5,
			life * _rng.randf_range(0.45, 1.0),
			w * 0.06,
			w * _rng.randf_range(0.15, 0.3),
			_rng.randf_range(0.8, 1.3),
			delay + _rng.randf() * 0.15,
			3.5,
			1.0
		)
	for i in 28 / k:
		var d := _rand_dir().normalized()
		d.y = absf(d.y) + 0.2
		_emit(
			_sparks,
			"sparks",
			pos,
			d * w * _rng.randf_range(0.3, 0.8),
			life * _rng.randf_range(0.5, 1.0),
			w * 0.012,
			w * 0.006,
			1.0,
			delay,
			0.8,
			1.0
		)
	for i in 10 / k:
		var d := _rand_dir()
		d.y = absf(d.y)
		_emit(
			_smoke,
			"smoke",
			pos + d * r * 1.2,
			Vector3(d.x, 1.5, d.z) * r * 0.35,
			life,
			w * 0.12,
			w * _rng.randf_range(0.35, 0.5),
			_rng.randf_range(0.07, 0.14),
			delay + life * 0.4,
			0.6,
			0.85
		)


## Modern IAF's fireball (ours, modern-iaf/docs/weapons.md §2; inferred from air-to-air kill and warhead test footage),
## `d` m across at `pos`: the flash's white-hot core; ragged tongues of fire thrown out unevenly, stretched along
## their way, slowing, cooling from yellow-white to dark red and fading within two to three seconds (longer for a larger
## one); dark smoke boiling out of the fire as it cools and lingering; hot sparks and dark fragments flung out and
## falling. A fire under 6 m (a round's strike, a burning piece) is a short flash with a few sparks and a wisp of smoke.
func fireball(pos: Vector3, d: float) -> void:
	var t := sqrt(d / 20.0)  # the time scale: a larger fire burns longer
	var big := d >= 6.0
	_emit(_fire, "fire", pos, Vector3.ZERO, 0.25 * t, d * 0.3, d * 0.55, 1.4, 0.0, 6.0, 1.0)  # the flash
	for i in 18 if big else 4:
		var dir := _rand_dir().normalized()
		dir = (dir + Vector3(0, 0.25, 0)).normalized()
		var v := dir * d * _rng.randf_range(0.9, 2.6) / t
		_emit(
			_fire,
			"fire",
			pos + dir * d * 0.08,
			v,
			_rng.randf_range(1.4, 2.6) * t if big else _rng.randf_range(0.3, 0.6),
			d * _rng.randf_range(0.12, 0.22),
			d * _rng.randf_range(0.3, 0.55),
			_rng.randf_range(1.6, 2.2) if big else 1.0,  # hotter: it stays yellow-orange longer as it cools
			_rng.randf() * 0.15 * t,
			2.2 / t,
			1.0,
			0.9 * t / maxf(d, 1.0)
		)
	for i in 18 if big else 5:
		var dir := (_rand_dir().normalized() + Vector3(0, 0.3, 0)).normalized()
		_emit(
			_sparks,
			"sparks",
			pos,
			dir * _rng.randf_range(25.0, 70.0) * (t if big else 0.5),
			_rng.randf_range(0.4, 1.1) * (t if big else 0.4),
			maxf(d * 0.012, 0.12),
			maxf(d * 0.006, 0.06),
			1.0,
			0.0,
			0.6,
			1.0
		)
	if not big:
		_emit(_smoke, "smoke", pos, Vector3(0, 1.0, 0), 1.5, d * 0.3, d * 0.9, 0.2, 0.08, 0.5, 0.5)
		return
	for i in 14:
		var dir := _rand_dir().normalized()
		var v := dir * _rng.randf_range(30.0, 90.0) * t
		var w := _rng.randf_range(0.15, 0.5)
		_emit(_debris, "debris", pos, v, _rng.randf_range(1.5, 3.0), w, w, _rng.randf_range(0.5, 1.0), 0.0, 0.25, 1.0)
	for i in 10:
		var dir := _rand_dir()
		_emit(
			_smoke,
			"smoke",
			pos + dir * d * 0.25,
			dir * d * 0.6 / t + Vector3(0, 1.5, 0),
			_rng.randf_range(6.0, 10.0) * t,
			d * 0.2,
			d * _rng.randf_range(0.55, 0.9),
			_rng.randf_range(0.05, 0.11),
			_rng.randf_range(0.5, 1.0) * t,
			1.2,
			0.9
		)


## An intercept's burning pieces (Modern IAF; damage_effects.gd `intercept`, their figures IafFx.burst's): from `pos`,
## each with its velocity (scene m/s), burning time (s) and size (m); slowed by the air, falling, cooling from
## white-yellow to red as they burn out, at least EMBER_PX wide so a far intercept's shower still shows.
func embers(pos: Vector3, vel: PackedVector3Array, life: PackedFloat32Array, size: PackedFloat32Array) -> void:
	for i in vel.size():
		_emit(_embers, "embers", pos, vel[i], life[i], size[i], size[i] * 0.5, 1.0, 0.0, 0.2, 1.0)


## Modern IAF's bomb hit on land (modern-iaf/docs/weapons.md §2 "Bomb hits"; inferred from photographs of bomb
## tests): `kg` of explosive at `pos` (scene, on the ground). Sizes go with the cube root of the charge (k = 1 for a
## Mk 82's 89 kg): a fireball about 20 m across · k gone in 1 s; white-hot fragments; dark earth and stones thrown up
## to about 60 m · k, falling back over 3–6 s; the dust's ring rolling out along the ground; the dust and smoke column
## rising to about 70 m · k, wider than high, and drifting for half a minute.
func bomb_hit(pos: Vector3, kg: float) -> void:
	var k := pow(maxf(kg, 5.0) / 89.0, 1.0 / 3.0)
	puff(pos + Vector3(0, 4.0 * k, 0), Vector3.ZERO, 1.1, 70.0 * k, 70.0 * k, 0, true, 0.0)
	for i in 40:
		var d := _rand_dir().normalized()
		d.y = absf(d.y) + 0.15
		var v := d.normalized() * _rng.randf_range(60.0, 140.0) * sqrt(k)
		_emit(_sparks, "sparks", pos, v, _rng.randf_range(0.4, 0.9), 0.5, 0.3, 1.0, 0.0, 0.3, 1.0)
	for i in 90:
		var a := _rng.randf() * TAU
		var tilt := _rng.randf_range(0.0, 0.75)  # rad from the vertical
		var d := Vector3(sin(tilt) * cos(a), cos(tilt), sin(tilt) * sin(a))
		var v := d * _rng.randf_range(12.0, 34.0) * sqrt(k)
		var w := _rng.randf_range(0.4, 1.4) * k
		_emit(_debris, "debris", pos, v, 2.0 * v.y / 9.8 + 0.3, w, w, _rng.randf_range(0.6, 1.2), 0.0, 0.05, 1.0)
	# The ground skirt: dust rolling out fast and lifting, slowed by the air.
	for i in 36:
		var a := TAU * i / 36.0 + _rng.randf_range(-0.1, 0.1)
		var d := Vector3(cos(a), _rng.randf_range(0.1, 0.35), sin(a))
		var g := 2.0 + _rng.randf_range(0.5, 0.7)
		var v := d * _rng.randf_range(24.0, 36.0) * k
		_emit(_smoke, "smoke", pos + d * 3.0 * k, v, _rng.randf_range(10.0, 18.0), 8.0 * k, 30.0 * k, g, 0.05, 1.2, 0.6)
	# The stem: earth and smoke strung out up the column (each puff stops at its speed / drag), brown-grey (the
	# dust's colour darkened: plain grey reads blue under the sky's light).
	for i in 24:
		var d := _rand_dir()
		var v := Vector3(d.x * 9.0, _rng.randf_range(10.0, 55.0), d.z * 9.0) * k
		var g := 2.0 + _rng.randf_range(0.3, 0.5)
		_emit(_smoke, "smoke", pos + d * 5.0 * k, v, _rng.randf_range(18.0, 28.0), 12.0 * k, 32.0 * k, g, 0.0, 0.8, 0.9)
	# The crown: a broad cauliflower of brown-grey dust and smoke, about 70 m · k up and wider.
	for i in 48:
		var d := _rand_dir()
		var v := Vector3(d.x * 42.0, _rng.randf_range(50.0, 64.0) + d.y * 12.0, d.z * 42.0) * k
		var g := 2.0 + _rng.randf_range(0.45, 0.8)
		_emit(
			_smoke, "smoke", pos + d * 4.0 * k, v, _rng.randf_range(22.0, 34.0), 10.0 * k, 38.0 * k, g, 0.05, 0.8, 0.9
		)


## One flame or smoke puff of a burning wreck (damage_effects.gd `burn`).
func burn(pos: Vector3, vel: Vector3, life: float, w0: float, w1: float, grey: float, alpha: float, fire: bool) -> void:
	if fire:
		_emit(_fire, "fire", pos, vel, life, w0, w1, grey, 0.0, 0.0, alpha)
	else:
		_emit(_smoke, "smoke", pos, vel, life, w0, w1, grey, 0.0, 0.0, alpha)


## The day's light on white water: 1 in the sun, a share of it at night (the puffs' and the foam's shaders are unlit).
func daylight() -> float:
	return 0.12 + 0.88 * clampf(_sun.light_energy, 0.0, 1.0) if is_instance_valid(_sun) else 1.0


## Modern IAF's hit on water (modern-iaf/docs/weapons.md §2 "Water hits"; inferred from photographs of shell and bomb
## splashes), its column `h` m high, at `pos` (scene, on the water): a column of white water thrown up and falling back
## by its own weight, a lower crown leaning out round it, and fine spray about its foot.
func water_hit(pos: Vector3, h: float) -> void:
	var v0 := sqrt(2.0 * 9.8 * h)
	var white := daylight()
	var big := h > 6.0
	# [how many, of v0 least and most, rad from the vertical at most, of h: width at birth and at the end, opacity]
	for part: Array in [
		[70 if big else 26, 0.25, 1.0, 0.07, 0.05, 0.13, 0.8],
		[40 if big else 10, 0.3, 0.6, 0.75, 0.04, 0.12, 0.6],
		[12 if big else 3, 0.3, 0.5, 0.5, 0.2, 0.7, 0.3],
	]:
		for i in part[0]:
			var a := _rng.randf() * TAU
			var tilt: float = part[3] * sqrt(_rng.randf())
			var v: float = v0 * _rng.randf_range(part[1], part[2])
			var d := Vector3(sin(tilt) * cos(a), cos(tilt), sin(tilt) * sin(a))
			var life := 2.0 * d.y * v / 9.8 + 0.3
			var w: float = h * _rng.randf_range(0.7, 1.3) * (1.0 if big else 1.4)
			_emit(_spray, "spray", pos, d * v, life, w * part[4], w * part[5], white, 0.0, 0.0, part[6], SPRAY_STRETCH)


## A missile / rocket trail point (trails.gd MISSILE kind) of owner `key` at `pos`, while its motor burns: the
## continuous smoke ribbon and the motor flame of missile_fx.gd.
func trail(key, pos: Vector3, diameter := 0.0) -> void:
	missiles.point(key, pos, false, diameter)


## The missile smoke and flame shaders drawn once under `parent`, a node in front of the camera (missile_fx.gd).
func warm_up(parent: Node3D) -> void:
	missiles.warm_up(parent)


## Contrails (ours): an aircraft model (aircraft_model.gd) above CONTRAIL_ALT leaves white condensation from each
## engine nozzle. With its flight `state` (IafFlight.state()) also the condensation of vapour_fx.gd.
func contrail(model: Node3D, state := {}) -> void:
	vapour.update(model, state)
	var flames: Array = model.get("flames") if model.get("flames") != null else []
	for i in flames.size():
		var pos: Vector3 = to_local(flames[i].get_parent().global_transform * flames[i].nozzle)
		var owner = model
		var key = [owner, i]
		if pos.y < CONTRAIL_ALT:
			_contrail_last.erase(key)
			continue
		var from: Vector3 = _contrail_last.get(key, pos)
		var n := clampi(ceili(from.distance_to(pos) / 3.0), 1, 24)
		for k in n:
			_emit(
				_smoke,
				"smoke",
				from.lerp(pos, float(k + 1) / n),
				_rand_dir() * 0.3,
				CONTRAIL_LIFE,
				1.2,
				9.0,
				1.0,
				0.0,
				0.0,
				0.5
			)
		_contrail_last[key] = pos
