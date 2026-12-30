# Explosions, debris and smoke of destroyed / damaged units (docs/damage.md §6). Timing, sizes,
# speeds and counts are the original's (the Tgen explosion object FUN_00416880 and its per-flag
# updates, the class switch FUN_0059df20, the damage-smoke emitter FUN_004d20a0); the drawing is
# ours: soft procedural billboards in one MultiMesh per material instead of the 1998 sprite strips
# (airexp1 / smoke3), and a short light for the one-frame lens flash.
# Positions are Godot scene coordinates (metres, Y up).
extends Node3D

const NightLights := preload("res://shared/terrain/night_lights.gd")
const ShaderWarmup := preload("res://shared/util/shader_warmup.gd")

const Gltf := preload("res://shared/util/gltf.gd")
const GpuFx := preload("res://shared/mission/gpu_fx.gd")
const ModelDetail := preload("res://shared/util/model_detail.gd")

## Explosion flag bits (FUN_00416880 / FUN_00416a70, docs/damage.md §6.1).
const F_SHATTER := 0x2
const F_SMOKE_TRAILS := 0x8
const F_FIREBALL := 0x10
const F_BURN_PIECES := 0x20
const F_NO_DELAY := 0x40
const F_KICK := 0x80
const F_PUFF := 0x100
const F_WHITE := 0x400
const F_COLUMN := 0x800
const F_REST := 0x1000
const F_CLUSTER := 0x2000
const F_FLASH := 0x4000
const F_SMALL_FIRE := 0x10000000
const F_SPLASH := 0x20000
const F_RING := 0x40000

## World size of a sprite: full width = 0.2 · size · texture width (FUN_00410690, docs/damage.md §6.1):
## AirExp1 (128 px, size 10) and smoke3 (64 px, size 1). Sprites are centred on their position.
const FIREBALL_WIDTH := 0.2 * 10.0 * 128.0
const SMALL_FIRE_WIDTH := FIREBALL_WIDTH * 0.15
const SMOKE_WIDTH := 0.2 * 1.0 * 64.0
const FIREBALL_TIME := 1.2
## Modern IAF's fireball (gpu_fx.gd fireball, ours): FIRE_PER_SIZE times the unit's size (explosion's `radius`: half
## its record's radius; a missile's burst, 6 m: about 21 m, a warhead with the fuel it lights; at most FIRE_MAX_M),
## a burning piece's, a gun round's and a bomblet's SMALL_FIRE_M across (inferred from air-to-air kill footage).
const FIRE_PER_SIZE := 3.5
## Modern IAF's fireball at most this wide (m): a ship's or a large building's size would make it the 1998 sprite's.
const FIRE_MAX_M := 40.0
const SMALL_FIRE_M := 4.0
## Modern IAF's smoke puff (damage smoke, the pieces' and streamers' trails, a burst's puff) at most this wide at its
## start (m; 3× at its end): the 1998 puff's 12.8 m, 38 m at its end, merged a falling jet's trail into one wall.
const SMOKE_M := 4.0
const PUFF_TIME := 2.5
## A smoke puff has faded in this long after its birth (gpu_fx.gd SMOKE_SHADER: 0.06 of its life).
const GROWN_S := 0.06 * PUFF_TIME
## A wheel fire's sprite (`wheel_fire`; its flames fill about the middle half), m.
const WHEEL_FIRE_M := 3.0
## Modern IAF's intercept (`intercept`): the flash at least FLASH_ROWS of the view's height wide and FLASH_GAIN
## bright, the glow round it SKY_GLOW of the light's reach across at SKY_GAIN (inferred: the footage's flashes that
## "illuminated the sky"; a share of the view, so a flash 10–20 km off still reads as one, whatever the resolution).
const FLASH_ROWS := 0.07
const FLASH_GAIN := 6.0
const SKY_GLOW := 0.5
const SKY_GAIN := 0.3
## The fireball's glow (over the fireball's particles, which are a few pixels from km away): at least FIRE_ROWS of the
## view's height wide, FIRE_GAIN bright, swelling and burning out as IafFx.burst_at gives.
const FIRE_ROWS := 0.04
const FIRE_GAIN := 3.0
## The exo sphere (IafFx.burst `sphere`, high intercepts): its blue-pink colour (the photo's "blue-pink ... plasma",
## campaign-plan.md §16.3) and brightness.
const SPHERE_COL := Color(0.75, 0.6, 1.0)
const SPHERE_GAIN := 0.35
## Intercept bursts that light their surroundings at once (inferred: a budget, not a source).
const BURST_LIGHTS := 12
## Water splash / ring (FUN_0058a420 sprite slots 10 / 11: w_splash.TGA 1.2 s, w_circle.TGA 2.4 s).
const SPLASH_TIME := 1.2
const RING_TIME := 2.4
## Gravity of pieces and streamers: z -= 15 t² (g = 30 world units / s²).
const PIECE_G := 30.0
## Smoke column (FUN_00416ed0 / FUN_00417000): 33 / (4 - L) puffs, one every 1.6 s, visible from 0.3 s
## until 36 / (4 - L) s; L = the VISUAL EFFECTS level 1..3 (1 − ftol(−2·slider), FUN_004d8ce0 → 0x7d1928),
## the only reader of that level.
var column_detail := 3
## Puff emitters (damage smoke, smoking pieces, streamers) spawn one puff per rendered frame in the
## original, so the density follows the frame rate; here a fixed 30 Hz "frame" (our choice).
const PUFF_RATE := 30.0
## Shatter: one piece per model polygon (FUN_004172b0). Without a model (tests), box chunks.
const PIECES := 24
## Our models are triangulated (and subdivided by --smooth): above this many triangles, neighbouring
## triangles (consecutive in the index list) fly together as one piece.
const MAX_MODEL_PIECES := 600
## A "large" piece (smoke trail, may flare) is an original polygon of more than 6 vertices; our
## triangles don't keep that, so the largest pieces by area, this share of them, count as large.
const LARGE_SHARE := 0.1
const SHATTER_SHADER := """
shader_type spatial;
render_mode cull_disabled;
uniform float age;
uniform float g = 30.0;
uniform sampler2D tex : source_color, filter_linear_mipmap, repeat_enable;
uniform bool has_tex = false;
uniform vec4 albedo : source_color = vec4(1.0);
varying float hide;
mat3 rot(vec3 a) {
	vec3 c = cos(a), s = sin(a);
	mat3 rx = mat3(vec3(1, 0, 0), vec3(0, c.x, s.x), vec3(0, -s.x, c.x));
	mat3 ry = mat3(vec3(c.y, 0, -s.y), vec3(0, 1, 0), vec3(s.y, 0, c.y));
	mat3 rz = mat3(vec3(c.z, s.z, 0), vec3(-s.z, c.z, 0), vec3(0, 0, 1));
	return rz * ry * rx;
}
void vertex() {
	// CUSTOM0 = centre (xyz) + start delay, CUSTOM1 = velocity + stop time, CUSTOM2 = spin + end time.
	float t = age - CUSTOM0.w;
	hide = (t < 0.0 || t > CUSTOM2.w) ? 1.0 : 0.0;
	float tf = clamp(t, 0.0, CUSTOM1.w);
	mat3 r = rot(CUSTOM2.xyz * tf);
	VERTEX = CUSTOM0.xyz + CUSTOM1.xyz * tf + vec3(0.0, -0.5 * g * tf * tf, 0.0) + r * VERTEX;
	NORMAL = r * NORMAL;
}
void fragment() {
	if (hide > 0.5) { discard; }
	vec4 c = albedo;
	if (has_tex) { c *= texture(tex, UV); }
	if (c.a < 0.5) { discard; }
	ALBEDO = c.rgb;
}
"""

## The puffs' sprites (the original look): a billboard of the instance's scale, the soft texture × the instance colour,
## unshaded, fogged, no depth write; mix (smoke) or add (fire, ADD defined). Behind a Volumetric cloud a sprite shows by
## the light the cloud lets through (clouds_behind.gdshaderinc).
const SPRITE_SHADER := """
shader_type spatial;
render_mode BLEND, unshaded, depth_draw_never, shadows_disabled;
DEFINES
#include "res://shared/terrain/clouds_behind.gdshaderinc"
uniform sampler2D tex : source_color, filter_linear_mipmap, repeat_enable;
void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(MAIN_CAM_INV_VIEW_MATRIX[0], MAIN_CAM_INV_VIEW_MATRIX[1],
		MAIN_CAM_INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0),
		vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0), vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0),
		vec4(0.0, 0.0, 0.0, 1.0));
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}
void fragment() {
	vec4 c = texture(tex, UV) * COLOR;
#ifdef ADD
	ALBEDO = c.rgb;
	ALPHA = c.a * clouds_through(SCREEN_UV, VIEWPORT_SIZE, length(VERTEX));
#else
	ALBEDO = clouds_mix(SCREEN_UV, VIEWPORT_SIZE, length(VERTEX), c.rgb);
	ALPHA = c.a;
#endif
}
"""

## The water splash and ring (w_splash.tga / w_circle.tga): fixed in the world, both sides, colour 0xFAFAFA, faded by
## the instance's transparency; behind a Volumetric cloud by the light it lets through.
const WATER_SHADER := """
shader_type spatial;
render_mode blend_mix, unshaded, depth_draw_never, cull_disabled, shadows_disabled;
#include "res://shared/terrain/clouds_behind.gdshaderinc"
uniform sampler2D tex : source_color, filter_linear_mipmap, repeat_enable, hint_default_white;
uniform vec4 albedo : source_color = vec4(1.0);
void fragment() {
	vec4 c = texture(tex, UV) * albedo;
	ALBEDO = clouds_mix(SCREEN_UV, VIEWPORT_SIZE, length(VERTEX), c.rgb);
	ALPHA = c.a;
}
"""

## Modern IAF's foam where the water was hit: a ring running out and slowing, broken-up foam left inside it, thinning
## as it ages (`f` 0..1).
const FOAM_SHADER := """
shader_type spatial;
render_mode blend_mix, unshaded, depth_draw_never, cull_disabled, shadows_disabled;
#include "res://shared/terrain/clouds_behind.gdshaderinc"
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform float light = 1.0;
instance uniform float f = 0.0;
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float n = texture(noise, UV * 0.9).r * 0.6 + texture(noise, UV * 2.3 + 0.37).g * 0.4;
	float r = length(p) + (n - 0.5) * 0.12;
	float front = 0.15 + 0.75 * sqrt(f);
	float ring = smoothstep(front - 0.16, front - 0.02, r) * (1.0 - smoothstep(front - 0.02, front + 0.03, r));
	float patch_a = (1.0 - smoothstep(front * 0.45, front * 0.9, r)) * smoothstep(0.3 + 0.4 * f, 0.55 + 0.4 * f, n);
	ALBEDO = clouds_mix(SCREEN_UV, VIEWPORT_SIZE, length(VERTEX), vec3(0.86, 0.9, 0.92) * light);
	ALPHA = clamp(ring * 0.6 * (1.0 - f) + patch_a, 0.0, 1.0) * (1.0 - f * f) * 0.7;
}
"""
## Modern IAF's column of water: SPLASH_M · scale² m high (inferred: 4 m for a cannon round, 36 m for a bomb), at most
## SPLASH_MAX_M; its foam FOAM_R of that in radius, lasting FOAM_TIME s and longer for a larger one.
const SPLASH_M := 4.0
const SPLASH_MAX_M := 45.0
const FOAM_R := 0.55
const FOAM_TIME := 4.0

const DecoyFx := preload("res://shared/weapons/decoy_fx.gd")

var _rng := RandomNumberGenerator.new()
## Live puffs: {pos, vel, age, life, w0, w1 (width at birth / death), grey, fire, delay}.
var _puffs: Array = []
var _pieces: Array = []  # {node, vel, spin, age, life, rest, ground_y, large, delay, smoke_t}
## Model shatters: {node, materials, age, end, large: [{c, vel, delay, stop, end, burn_t, smoke_t}], smoke, burn}
var _shards: Array = []
var _shard_shader: Shader
## A model shatter's vertex format: CUSTOM0..2 carry each piece's offset, velocity and spin (SHATTER_SHADER).
const SHARD_FORMAT := (
	Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
	| Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT
	| Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM2_SHIFT
)
var _streamers: Array = []
var _columns: Array = []  # {pos, age, n, end}
var _clusters: Array = []  # {age, end, subs: [{pos, delay, column, done}]}
var _smokers := {}  # Node3D -> accumulated time (damage smoke, FUN_004d20a0)
var _smoke_last := {}  # Node3D -> where its last puff was laid (Modern IAF)
var _smoke_at := {}  # Node3D -> the damaged place in its own frame (Modern IAF's jets)
var _water: Array = []  # {node, ring, pos, age, life, scale}
## Intercepts' flashes and light pulses fading (Modern IAF, `intercept`): {flash, sky, light, age, b (IafFx.burst)}.
var _bursts: Array = []
## Intercepts done (both looks; tests).
var intercepts := 0
var _water_mats := {}  # ring? (or "foam") -> material
var _mm_smoke: MultiMeshInstance3D
var _mm_fire: MultiMeshInstance3D
## Detailed effects (Preferences > Graphics > MORE, gpu_fx.gd): the puffs drawn as GPU particles; null = the original
## look.
var gpu: Node3D
## Puffs spawned so far (both looks; tests compare the two).
var spawned := 0
## Terrain height at a scene position (null when unknown), supplied by the host.
var ground_at: Callable


func _ready() -> void:
	column_detail = effects_level(float(Settings.visual_effects))
	_mm_smoke = _make_layer(false)
	_mm_fire = _make_layer(true)
	if Settings.particle_effects:
		gpu = GpuFx.new()
		add_child(gpu)


## The renderer's VISUAL EFFECTS level 1..3 from the slider 0 / 0.5 / 1 (FUN_004d8ce0).
static func effects_level(slider: float) -> int:
	return clampi(1 + floori(2.0 * slider + 1e-4), 1, 3)


## The scene frame's origin moved by `s` (terrain_view.gd `_move_origin`): every kept place less `s`, and the
## child nodes placed in the scene frame (pieces, shards, splashes, bursts); the puff layers stay at the origin
## (filled from the puffs each frame) and the GPU pools move their own (gpu_fx.gd).
func move_origin(s: Vector3) -> void:
	for c in get_children():
		if c is Node3D and not c.top_level and not c.has_method("move_origin") and c != _mm_smoke and c != _mm_fire:
			c.position -= s
	for list in [_puffs, _columns, _water, _bursts, _streamers]:
		for e in list:
			e.pos -= s
	for e in _streamers:
		for it in e.items:
			it.p -= s
	for c in _clusters:
		for b in c.subs:
			b.pos -= s
	for e in _shards:
		for p in e.large:
			p.c -= s
	for n in _smoke_last:
		_smoke_last[n] -= s


func _make_layer(fire: bool) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	var quad := QuadMesh.new()
	var mat := ShaderMaterial.new()
	mat.shader = ShaderWarmup.shader(
		SPRITE_SHADER.replace("BLEND", "blend_add" if fire else "blend_mix").replace(
			"DEFINES", "#define ADD" if fire else ""
		)
	)
	mat.set_shader_parameter("tex", _soft_texture(fire))
	quad.material = mat
	mm.mesh = quad
	var inst := MultiMeshInstance3D.new()
	inst.multimesh = mm
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(inst)
	return inst


## A soft round sprite (smoke: grey noise-free blob; fire: hot core).
static func _soft_texture(fire: bool) -> Texture2D:
	var n := 64
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var d := Vector2(x - n / 2.0 + 0.5, y - n / 2.0 + 0.5).length() / (n / 2.0)
			var a := clampf(1.0 - d, 0.0, 1.0)
			a = a * a * (3.0 - 2.0 * a)
			if fire:
				img.set_pixel(x, y, Color(1.0, lerpf(0.35, 0.95, a), lerpf(0.05, 0.6, a * a), a))
			else:
				img.set_pixel(x, y, Color(1, 1, 1, a * 0.85))
	return ImageTexture.create_from_image(img)


# --- the explosion object (FUN_00416880) ---------------------------------------------------------


## What a destroyed unit's explosion looks like (FUN_0059df20) by unit class, bdb type code (0x5b4)
## and where it is: `low` = below ground + 10.5 m (0x6119ec), `water` = terrain type 1 / 2
## (terraintype.dat under the unit). Returns {flags, scale, duration} ({} = none); the constructor's
## scale 4 and the event duration 95 s unless the class says otherwise. Aircraft low on land also
## place a crater 1 s later (CreateCraterEv; the pool of class-0x1f objects is empty in the shipped
## data). The sound is SFX_AIRCRAFT_EXPLODED for every unit class (code 0x11).
static func explosion_for(klass: int, type_code: int, low: bool, water: bool) -> Dictionary:
	var e := {"flags": 0, "scale": 4.0, "duration": 95.0}
	match klass:
		1, 2, 3, 0x1c:
			e.flags = (0x640ba if water else 0x58ba) if low else 0x407a
		5, 10:
			e.flags = 0x58ba
		6, 8, 9, 0xb:
			e.flags = 0x188a
		0xc, 0xd:
			if type_code == 410:
				e.flags = 0x4810
			elif type_code == 420:
				e.flags = 0x1892
				e.scale = 2.0
			else:
				e.flags = 0x800
		0xf, 0x10:
			e.flags = 0x640ba
			e.scale = 1.5
		_:
			return {}
	return e


## One explosion event at `pos`: `flags` as above, `scale` (param[7]), `duration` (param[6], the
## lifetime of the whole event), `ground_y` = terrain height under it, `radius` = the unit's size
## (the shatter pieces start within it).
func explosion(
	pos: Vector3, flags: int, scale: float, duration: float, ground_y: float, radius := 6.0, model: Node3D = null
) -> void:
	if flags & F_FLASH:
		_flash(pos)
	# The event ends at `duration` (FUN_004167b0 frees it), cutting a longer sprite animation short.
	if flags & F_FIREBALL:
		_fire(pos, minf(FIREBALL_TIME, duration), FIREBALL_WIDTH, FIRE_PER_SIZE * radius)
	if flags & F_SMALL_FIRE:
		_fire(pos, minf(FIREBALL_TIME, duration), SMALL_FIRE_WIDTH, SMALL_FIRE_M)
	if flags & F_SPLASH:
		_water_fx(pos, false, minf(SPLASH_TIME, duration), scale)
	if flags & F_RING:
		_water_fx(pos, true, minf(RING_TIME, duration), scale)
	if flags & F_PUFF:
		smoke_puff(pos, flags & F_WHITE != 0)
	if flags & F_SHATTER:
		if model == null or not _shatter_model(model, pos, flags, scale, duration, ground_y):
			_shatter(pos, flags, scale, duration, ground_y, radius)
	elif flags & F_SMOKE_TRAILS:
		_streamers_at(pos, scale)
	if flags & F_COLUMN:
		_columns.append({"pos": pos, "age": 0.0, "n": 33 / (4 - column_detail), "born": 0, "end": duration})
	if flags & F_CLUSTER:
		_cluster(pos, radius, duration)


## 0x2000 (FUN_00418000 / FUN_004181c0): 48 sub-bursts in 3 rings of 16, 10 m below the burst; ring
## radius r = max(radius, 5)·0.65^k, each burst at r ± a jitter of 0.15·r (rand % 2j + r − j), the
## angle stepping −π/8 (−π/16 more per ring); each goes off after (rand & 7)·0.1 s as a small fire,
## every second one with a 5 s smoke column; the bursts end with the event (age / duration ≥ 1).
func _cluster(pos: Vector3, radius: float, duration: float) -> void:
	var subs := []
	var r := maxf(radius, 5.0)
	var a := 0.0
	for ring in 3:
		var j := maxi(int(r * 0.15), 1)
		for k in 16:
			var d := float(_rng.randi() % (2 * j)) + r - float(j)
			subs.append(
				{
					"pos": pos + Vector3(cos(a) * d, -10.0, -sin(a) * d),
					"delay": float(_rng.randi() & 7) * 0.1,
					"column": subs.size() % 2 == 1,
					"done": false
				}
			)
			a -= PI / 8.0
		r *= 0.65
		a -= PI / 16.0
	_clusters.append({"age": 0.0, "end": duration, "subs": subs})


func _update_clusters(delta: float) -> void:
	for c in _clusters.duplicate():
		c.age += delta
		for b in c.subs:
			if not b.done and c.age > b.delay:
				b.done = true
				_fire(b.pos, FIREBALL_TIME, SMALL_FIRE_WIDTH, SMALL_FIRE_M)
				if b.column:
					_columns.append({"pos": b.pos, "age": 0.0, "n": 33 / (4 - column_detail), "born": 0, "end": 5.0})
		if c.age >= c.end or c.subs.all(func(b): return b.done):
			_clusters.erase(c)


## 0x100: smoke3 puff, 2.5 s, width 1x -> 3x, grey 40 (0x400: white), rising 5.6..10.1 m/s with
## ±2.4 m/s sideways jitter, drifting with the wind (GpuFx.wind; zero, the original, without Better physics' wind).
## The flare's smoke (0x8000, docs/weapons.md §10) is the same puff with its own `life` and start `width`.
## `aged`: born this long ago (s), past its fading in: a jet's trail starts at the jet (_process).
func smoke_puff(pos: Vector3, white := false, life := PUFF_TIME, width := SMOKE_WIDTH, aged := 0.0) -> void:
	if gpu != null and not Settings.original_art():
		width = minf(width, SMOKE_M)
	var v := Vector3((_rng.randi() & 15) - 8, 8.0 + ((_rng.randi() & 15) - 8) * 0.3, (_rng.randi() & 15) - 8)
	v.x *= 0.3
	v.z *= 0.3
	_add_puff(pos - v * aged, v, life, width, width * 3.0, 255 if white else 40, false, 0.0, aged)


## A fireball (0x10) or small fire (0x10000000) `width` m across (the 1998 sprite) living `life` s; Modern IAF's own
## (gpu_fx.gd fireball) `d` m across: the size of what burns, not the 1998 sprite's.
func _fire(pos: Vector3, life: float, width: float, d: float) -> void:
	if gpu != null and not Settings.original_art():
		spawned += 1
		gpu.fireball(pos, minf(d, FIRE_MAX_M))
		return
	_add_puff(pos, Vector3.ZERO, life, width, width, 250, true, 0.0)


## A burning wheel at `pos`: a small fire and its dark smoke, called several times a second while it burns.
func wheel_fire(pos: Vector3) -> void:
	_add_puff(pos, Vector3.ZERO, 0.6, WHEEL_FIRE_M, WHEEL_FIRE_M, 250, true, 0.0)
	smoke_puff(pos + Vector3.UP * 0.5, false, PUFF_TIME, 1.0)


func _add_puff(
	pos: Vector3, vel: Vector3, life: float, w0: float, w1: float, grey: int, fire: bool, delay: float, aged := 0.0
) -> void:
	spawned += 1
	if gpu != null:
		gpu.puff(pos, vel, life, w0, w1, grey, fire, delay, aged)
		return
	_puffs.append(
		{
			"pos": pos,
			"vel": vel,
			"age": 0.0,
			"life": life,
			"w0": w0,
			"w1": w1,
			"grey": grey,
			"fire": fire,
			"delay": delay
		}
	)


## A moving thing's trail puff at `pos` (a piece's or streamer's, `owner` its record): Modern IAF's narrower puffs
## (SMOKE_M) are laid at most 0.6 of a puff apart along its way since its last one, so the trail is one band of smoke.
func _trail_puff(owner: Dictionary, pos: Vector3) -> void:
	if gpu == null or Settings.original_art():
		smoke_puff(pos)
		return
	_laid_puffs(owner.get("puff_at", pos), pos)
	owner.puff_at = pos


## Puffs along `from` → `pos`, at most 0.6 SMOKE_M apart (8 a step at most), the last at `pos`.
func _laid_puffs(from: Vector3, pos: Vector3, aged := 0.0) -> void:
	var n := clampi(ceili(from.distance_to(pos) / (SMOKE_M * 0.6)), 1, 8)
	for k in n:
		smoke_puff(from.lerp(pos, (k + 1.0) / n), false, PUFF_TIME, SMOKE_WIDTH, aged)


## 0x20000 splash (FUN_00418530) and 0x40000 ring (FUN_004188b0), drawn each frame at t = age / sprite time,
## S = the event's scale, fixed in the world (not turned to the camera), no z-write:
## - splash: two crossed vertical quads of w_splash.TGA standing on the burst point, height 14·S·sin(πt),
##   half-width 1.6·S·(t + 0.2), colour 0xFFFAFAFA;
## - ring: one level quad of w_circle.TGA 0.1 m above it, half-size 9.6·S·t, colour 0xFAFAFA with alpha
##   255·(1 − t).
## Modern IAF's own with Detailed effects: gpu_fx.gd water_hit, and the foam in the ring's place (`_foam`).
func _water_fx(pos: Vector3, ring: bool, life: float, scale: float) -> void:
	if gpu != null and not Settings.original_art():
		var h := minf(SPLASH_M * scale * scale, SPLASH_MAX_M)
		if ring:
			_foam(pos, h)
		else:
			gpu.water_hit(pos, h)
		return
	if not _water_mats.has(ring):
		var mat := ShaderMaterial.new()
		mat.shader = ShaderWarmup.shader(WATER_SHADER)
		mat.set_shader_parameter("albedo", Color8(250, 250, 250))
		mat.set_shader_parameter(
			"tex",
			DecoyFx._texture("w_circle.png" if ring else "w_splash.png", "w_circle.tga" if ring else "w_splash.tga")
		)
		_water_mats[ring] = mat
	var node := Node3D.new()
	var quads := 1 if ring else 2
	for k in quads:
		var mi := MeshInstance3D.new()
		var m: PrimitiveMesh = PlaneMesh.new() if ring else QuadMesh.new()
		m.size = Vector2.ONE
		if not ring:
			(m as QuadMesh).center_offset = Vector3(0, 0.5, 0)  # standing on the burst point
		mi.mesh = m
		mi.material_override = _water_mats[ring]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.rotation.y = PI / 2.0 * k
		node.add_child(mi)
	add_child(node)
	var w := {"node": node, "ring": ring, "pos": pos, "age": 0.0, "life": life, "scale": scale}
	_water.append(w)
	water_transform(w)


## The foam of a water hit whose column is `h` m high, level on the water at `pos`.
func _foam(pos: Vector3, h: float) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = PlaneMesh.new()
	mi.mesh.size = Vector2.ONE * 2.0 * h * FOAM_R
	mi.material_override = _foam_material()
	mi.material_override.set_shader_parameter("light", gpu.daylight())
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.rotation.y = _rng.randf() * TAU
	add_child(mi)
	mi.position = pos + Vector3(0, 0.15, 0)
	_water.append({"node": mi, "foam": true, "pos": pos, "age": 0.0, "life": FOAM_TIME + h * 0.15})


func _foam_material() -> ShaderMaterial:
	if not _water_mats.has("foam"):
		var mat := ShaderMaterial.new()
		mat.shader = ShaderWarmup.shader(FOAM_SHADER)
		mat.set_shader_parameter("noise", GpuFx.noise_texture())
		_water_mats["foam"] = mat
	return _water_mats["foam"]


## A splash / ring at its age (FUN_00418530 / FUN_004188b0); the ring fades by its instance transparency.
static func water_transform(w: Dictionary) -> void:
	var t: float = w.age / (RING_TIME if w.ring else SPLASH_TIME)
	var s: float = w.scale
	var node: Node3D = w.node
	if w.ring:
		var half := maxf(9.6 * s * t, 0.01)
		node.position = w.pos + Vector3(0, 0.1, 0)
		node.scale = Vector3(2.0 * half, 1.0, 2.0 * half)
		for mi in node.get_children():
			(mi as MeshInstance3D).transparency = t
	else:
		var half := 1.6 * s * (t + 0.2)
		node.position = w.pos
		node.scale = Vector3(2.0 * half, maxf(14.0 * s * sin(PI * t), 0.01), 2.0 * half)


func _update_water(delta: float) -> void:
	for i in range(_water.size() - 1, -1, -1):
		var w: Dictionary = _water[i]
		w.age += delta
		if w.age >= w.life:
			w.node.queue_free()
			_water.remove_at(i)
			continue
		if w.has("foam"):
			w.node.set_instance_shader_parameter("f", w.age / w.life)
			continue
		water_transform(w)


## Modern IAF's intercept of a threat (a drone, a cruise missile, a ballistic warhead; campaign-plan.md §16.3) named
## `name` at `pos` (this node's frame, its height `pos.y`), its figures and curves IafFx's (crates/iaf-avionics/src/
## fx.rs): the "bright orange flash" at least FLASH_ROWS of the view wide, the fireball swelling and burning out, a
## wide faint glow round it that lights the haze and the cloud (SKY_GLOW times the light's reach), high up the thin
## air's blue-pink sphere, the burning pieces falling, a light that lights the ground below, and the same pulse on the
## missiles' smoke nearby (missile_fx.gd `flash_light`). Without Detailed effects (no `gpu`): the class explosion alone.
func intercept(pos: Vector3, name: String) -> void:
	intercepts += 1
	if gpu == null:
		return
	var b: Dictionary = IafFx.burst(name, pos.y, intercepts)
	var vp := get_viewport()
	var rows := vp.get_visible_rect().size.y if vp != null else 1080.0
	gpu.fireball(pos, b.fireball_m)
	gpu.embers(pos, b.vel, b.life, b.size)
	var flash: MeshInstance3D = gpu.missiles.glow(b.flash_m, FLASH_ROWS * rows)
	var sky: MeshInstance3D = gpu.missiles.glow(b.light_m * SKY_GLOW)
	var fire: MeshInstance3D = gpu.missiles.glow(b.fireball_m, FIRE_ROWS * rows)
	var sphere: MeshInstance3D = gpu.missiles.glow(b.sphere_m) if b.sphere > 0.0 else null
	var nodes: Array = [flash, sky, fire, sphere]
	var l: OmniLight3D = null
	# At most BURST_LIGHTS bursts light their surroundings at once (the Iris Xe's lights per cluster); the rest glow.
	if _bursts.reduce(func(c, u): return c + int(u.light != null), 0) < BURST_LIGHTS:
		l = OmniLight3D.new()
		l.layers = NightLights.LAYER
		l.light_color = Color(1.0, 0.7, 0.4)
		l.omni_range = b.light_m
		l.omni_attenuation = 2.0
		l.shadow_enabled = false
		l.add_to_group("scenery_lit")  # lights the buildings per pixel (scenery.gd LIT_GROUP)
		nodes.append(l)
	for n in nodes:
		if n != null:
			add_child(n)
			n.position = pos
	if sphere != null:
		sphere.set_instance_shader_parameter("tint", SPHERE_COL)
	var u := {
		"flash": flash,
		"sky": sky,
		"fire": fire,
		"sphere": sphere,
		"light": l,
		"age": 0.0,
		"b": b,
		"pos": pos,
		"name": name
	}
	_bursts.append(u)
	_update_bursts(0.0)


func _update_bursts(delta: float) -> void:
	var lit: Array = []  # [pos, strength, reach] for the missiles' smoke
	for i in range(_bursts.size() - 1, -1, -1):
		var u: Dictionary = _bursts[i]
		u.age += delta
		var b: Dictionary = u.b
		# [flash, fireball size, fireball brightness, light, sphere size, sphere brightness, done]
		var g: PackedFloat32Array = IafFx.burst_at(u.name, b.height, u.age)
		if g[6] > 0.0:
			for n in [u.flash, u.sky, u.fire, u.sphere, u.light]:
				if n != null:
					n.queue_free()
			_bursts.remove_at(i)
			continue
		if u.light != null:
			u.light.light_energy = b.light_energy * g[3]
		u.flash.set_instance_shader_parameter("gain", FLASH_GAIN * g[0])
		u.sky.set_instance_shader_parameter("gain", SKY_GAIN * g[3])
		u.fire.set_instance_shader_parameter("gain", FIRE_GAIN * g[2])
		u.fire.scale = Vector3.ONE * b.fireball_m * g[1]
		if u.sphere != null:
			u.sphere.set_instance_shader_parameter("gain", SPHERE_GAIN * g[5])
			u.sphere.scale = Vector3.ONE * b.sphere_m * maxf(g[4], 0.05)
		if g[3] > 0.0:
			lit.append([to_global(u.pos), b.light_energy * g[3], b.light_m])
	if gpu != null:
		gpu.missiles.flash_light(lit)


## 0x4000: the lens flash, drawn for one frame in the original; a 0.1 s light here.
func _flash(pos: Vector3) -> void:
	var l := OmniLight3D.new()
	l.layers = NightLights.LAYER
	l.light_color = Color(1.0, 0.85, 0.6)
	l.light_energy = 16.0
	l.omni_range = 600.0
	l.add_to_group("scenery_lit")  # lights the buildings per pixel (scenery.gd LIT_GROUP)
	add_child(l)
	l.position = pos
	var t := create_tween()
	t.tween_property(l, "light_energy", 0.0, 0.1)
	t.tween_callback(l.queue_free)


## Modern IAF's bomb hit on land (gpu_fx.gd bomb_hit: fireball, fragments, thrown earth, the dust's ring and the
## column), `kg` of explosive, with a lens flash; without Detailed effects the original's 0x4008 (flash, streamers,
## column).
func bomb_hit(pos: Vector3, kg: float, ground_y: float) -> void:
	if gpu == null:
		explosion(pos, F_FLASH | F_SMOKE_TRAILS, 4.0, 95.0, ground_y)
		return
	_flash(pos + Vector3(0, 5, 0))
	gpu.bomb_hit(pos, kg)


## One puff of a burning wreck (wrecks.gd; IafWreck.step): `grey` 0..1, a flame's its heat.
func burn(pos: Vector3, vel: Vector3, life: float, w0: float, w1: float, grey: float, alpha: float, fire: bool) -> void:
	if gpu != null:
		gpu.burn(pos, vel, life, w0, w1, grey, alpha, fire)
	else:
		_add_puff(pos, vel, life, w0, w1, 250 if fire else int(grey * 255.0), fire, 0.0)


## The pieces' material of a shatter without the unit's model.
static func _debris_material() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.16, 0.15, 0.14)
	return mat


## The shader of a model shatter's pieces, made once.
func _shard() -> Shader:
	if _shard_shader == null:
		_shard_shader = ShaderWarmup.shader(SHATTER_SHADER)
	return _shard_shader


## Draws both debris materials once, too small to see, in front of `camera` until the node is freed: the flight
## scene calls it behind its loading screen (as Gltf.ModelDetail.warm_up), so the first debris in flight compiles no
## shader (≈ 1.3 s on a cold shader cache, docs/rendering.md §1.6). Shadows stay on: the shadow pass compiles too.
func warm_up(camera: Camera3D) -> Node3D:
	var n := Node3D.new()
	n.name = "DebrisWarmUp"
	var box := BoxMesh.new()
	box.size = Vector3.ONE * 0.001
	box.material = _debris_material()
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3.ZERO, Vector3(0.001, 0, 0), Vector3(0, 0.001, 0)])
	arr[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.BACK, Vector3.BACK, Vector3.BACK])
	arr[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])
	var zeros := PackedFloat32Array()
	zeros.resize(12)
	for k in [Mesh.ARRAY_CUSTOM0, Mesh.ARRAY_CUSTOM1, Mesh.ARRAY_CUSTOM2]:
		arr[k] = zeros
	var shard := ArrayMesh.new()
	shard.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, SHARD_FORMAT)
	var sm := ShaderMaterial.new()
	sm.shader = _shard()
	shard.surface_set_material(0, sm)
	for m in [box, shard]:
		var mi := MeshInstance3D.new()
		mi.mesh = m
		mi.position = Vector3(0.0, 0.0, -0.5)
		n.add_child(mi)
	if gpu != null and not Settings.original_art():
		var foam := MeshInstance3D.new()
		foam.mesh = QuadMesh.new()
		foam.mesh.size = Vector2.ONE * 0.001
		foam.material_override = _foam_material()
		foam.position = Vector3(0.0, 0.0, -0.5)
		n.add_child(foam)
	# Modern IAF's tracer streak and muzzle flash (player_weapons.gd), loaded here: that script preloads this one.
	if not Settings.original_art():
		var pw: Script = load("res://shared/weapons/player_weapons.gd")
		for tr: Node3D in [pw.tracer(), pw.muzzle_flash()]:
			tr.position = Vector3(0.0, 0.0, -0.5)
			tr.scale = Vector3.ONE * 0.001
			n.add_child(tr)
	camera.add_child(n)
	if gpu != null:
		gpu.warm_up(n)
	return n


## 0x2: the model shatters (FUN_004172b0 / FUN_00417610): each piece flies at
## (offset + base) · k · scale, k in {0.5, 1, 1.5}, base = 5 up with 0x80; spin up to ±0.96 rad/s;
## g = 30; life (1 + rand%100·0.01) · duration · 0.5; start delay 0..0.3 s unless 0x40. With 0x1000
## pieces come to rest at the origin altitude - 0.5 and lie there (ours: on the terrain under each
## piece, so a crash up to 10.5 m above the ground or on a slope leaves no pieces in the air), else
## they vanish at the ground.
## With 0x8 large flying pieces trail smoke; with 0x20 they may flare into a small fire (1/32 per
## frame) and vanish.
func _shatter(pos: Vector3, flags: int, scale: float, duration: float, ground_y: float, radius: float) -> void:
	var mat := _debris_material()
	for i in PIECES:
		# A polygon's position in the model: a random point within the unit's size (ours).
		var off := Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-0.25, 0.4), _rng.randf_range(-1, 1)) * radius
		var base := Vector3(0, 5.0, 0) if flags & F_KICK else Vector3.ZERO
		var k: float = [0.5, 1.0, 1.5][_rng.randi() % 3]
		var box := BoxMesh.new()
		box.size = Vector3(_rng.randf_range(0.4, 2.0), _rng.randf_range(0.1, 0.5), _rng.randf_range(0.4, 2.0))
		box.material = mat
		var node := MeshInstance3D.new()
		node.mesh = box
		node.position = pos + off
		node.visible = flags & F_NO_DELAY != 0
		add_child(node)
		(
			_pieces
			. append(
				{
					"node": node,
					"vel": (off + base) * k * scale,
					"spin":
					Vector3((_rng.randi() & 63) - 32, (_rng.randi() & 63) - 32, (_rng.randi() & 63) - 32) * 0.03,
					"age": 0.0,
					"life": (1.0 + (_rng.randi() % 100) * 0.01) * duration * 0.5,
					"delay": 0.0 if flags & F_NO_DELAY else (_rng.randi() % 100) * 0.003,
					"rest": flags & F_REST != 0,
					"ground_y": ground_y,
					"large": i % 3 == 0,
					"smoke": flags & F_SMOKE_TRAILS != 0,
					"burn": flags & F_BURN_PIECES != 0,
					"smoke_t": 0.0,
					"resting": false,
				}
			)
		)


## 0x2 with the unit's model (FUN_004172b0): one piece per polygon, starting where it is drawn. Its
## velocity is (centre in the model frame, rotated with the unit, + base) · k · scale with the other
## rules as `_shatter`; the original's "large" polygons (> 6 vertices) are our largest by area. All
## pieces of one material are one mesh moved by a shader (CUSTOM0..2 per piece); the CPU solves when
## each piece reaches the terrain (rest there with 0x1000, else vanish) and runs the large pieces'
## smoke and fire. Returns false when the model has no triangles.
func _shatter_model(model: Node3D, pos: Vector3, flags: int, scale: float, duration: float, ground_y: float) -> bool:
	var to_scene := global_transform.affine_inverse()  # this node's frame: the scene's (the floating origin)
	var root_inv := (to_scene * model.global_transform).affine_inverse()
	var basis := model.global_transform.basis.orthonormalized()
	var base := Vector3(0, 5.0, 0) if flags & F_KICK else Vector3.ZERO
	var groups := {}  # material -> {v, n, uv, c0, c1, c2}
	var all: Array = []  # [area, centre, vel, delay, stop, end]
	var tris := 0
	var meshes: Array = model.find_children("*", "MeshInstance3D", true, false)
	if model is MeshInstance3D:
		meshes.append(model)
	# Only array meshes (the model's polygons): an ImmediateMesh (e.g. the jet's drawn lines) has none.
	meshes = meshes.filter(func(mi): return mi.mesh is ArrayMesh and not mi.has_meta("plume"))
	for mi in meshes:
		if _shown_in(mi, model):
			for si in mi.mesh.get_surface_count():
				if mi.mesh.surface_get_primitive_type(si) == Mesh.PRIMITIVE_TRIANGLES:
					var n_ix: int = mi.mesh.surface_get_array_index_len(si)
					tris += (n_ix if n_ix > 0 else mi.mesh.surface_get_array_len(si)) / 3
	if tris == 0:
		return false
	var per := ceili(float(tris) / MAX_MODEL_PIECES)
	for mi in meshes:
		if mi.mesh == null or not _shown_in(mi, model):
			continue
		var xf: Transform3D = to_scene * mi.global_transform
		for si in mi.mesh.get_surface_count():
			if mi.mesh.surface_get_primitive_type(si) != Mesh.PRIMITIVE_TRIANGLES:
				continue
			var mat: Material = ModelDetail.base_material(mi.get_active_material(si))
			if not groups.has(mat):
				groups[mat] = {
					"v": PackedVector3Array(),
					"n": PackedVector3Array(),
					"uv": PackedVector2Array(),
					"c0": PackedFloat32Array(),
					"c1": PackedFloat32Array(),
					"c2": PackedFloat32Array()
				}
			var g: Dictionary = groups[mat]
			# The parse's arrays, not the mesh's own: reading those back waits for the GPU (Gltf.surface_arrays).
			var cut: Dictionary = IafFx.cut(Gltf.surface_arrays(mi.mesh, si), xf, per)
			var rows := [PackedFloat32Array(), PackedFloat32Array(), PackedFloat32Array()]
			for k in cut.centre.size():
				var c: Vector3 = cut.centre[k]
				var kk: float = [0.5, 1.0, 1.5][_rng.randi() % 3]
				var vel: Vector3 = (basis * (root_inv * c) + base) * kk * scale
				var delay := 0.0 if flags & F_NO_DELAY else (_rng.randi() % 100) * 0.003
				var life := (1.0 + (_rng.randi() % 100) * 0.01) * duration * 0.5
				var stop := _ground_time(c, vel, life, ground_y)
				var end := life if (flags & F_REST and stop < life) else minf(stop, life)
				var spin := Vector3((_rng.randi() & 63) - 32, (_rng.randi() & 63) - 32, (_rng.randi() & 63) - 32) * 0.03
				var rel := c - pos
				rows[0].append_array([rel.x, rel.y, rel.z, delay])
				rows[1].append_array([vel.x, vel.y, vel.z, stop])
				rows[2].append_array([spin.x, spin.y, spin.z, end])
				all.append([cut.area[k], c, vel, delay, stop, end])
			g.v.append_array(cut.v)
			g.n.append_array(cut.n)
			g.uv.append_array(cut.uv)
			for k in 3:
				g["c%d" % k].append_array(IafFx.cut_rows(rows[k], cut.v.size(), per))
	var node := MeshInstance3D.new()
	var mesh := ArrayMesh.new()
	var mats: Array = []
	for mat in groups:
		var g: Dictionary = groups[mat]
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = g.v
		arr[Mesh.ARRAY_NORMAL] = g.n
		arr[Mesh.ARRAY_TEX_UV] = g.uv
		arr[Mesh.ARRAY_CUSTOM0] = g.c0
		arr[Mesh.ARRAY_CUSTOM1] = g.c1
		arr[Mesh.ARRAY_CUSTOM2] = g.c2
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, SHARD_FORMAT)
		var sm := ShaderMaterial.new()
		sm.shader = _shard()
		if mat is BaseMaterial3D:
			sm.set_shader_parameter("albedo", mat.albedo_color)
			if mat.albedo_texture != null:
				sm.set_shader_parameter("tex", mat.albedo_texture)
				sm.set_shader_parameter("has_tex", true)
		mesh.surface_set_material(mesh.get_surface_count() - 1, sm)
		mats.append(sm)
	node.mesh = mesh
	node.position = pos
	node.extra_cull_margin = 16384.0  # the vertices move in the shader
	add_child(node)
	# The largest pieces trail smoke (0x8) and may flare into a small fire and vanish (0x20).
	all.sort_custom(func(x, y): return x[0] > y[0])
	var large: Array = []
	for i in ceili(all.size() * LARGE_SHARE):
		var e: Array = all[i]
		large.append({"c": e[1], "vel": e[2], "delay": e[3], "stop": e[4], "end": e[5], "smoke_t": 0.0, "burnt": false})
	var last := 0.0
	for e in all:
		last = maxf(last, e[3] + e[5])
	_shards.append(
		{
			"node": node,
			"mats": mats,
			"age": 0.0,
			"last": last,
			"large": large,
			"smoke": flags & F_SMOKE_TRAILS != 0,
			"burn": flags & F_BURN_PIECES != 0
		}
	)
	return true


## `mi` is drawn as part of `model` (its own and its parents' visibility below the model; the model
## itself may be hidden, e.g. the player's jet in the cockpit view).
static func _shown_in(mi: Node3D, model: Node3D) -> bool:
	var n: Node = mi
	while n != null and n != model:
		if n is Node3D and not n.visible:
			return false
		n = n.get_parent()
	return true


## When a piece from `c` at `vel` (g = 30) reaches the terrain: the ballistic time to the height under
## its landing point, refined three times; `life` when it never does.
func _ground_time(c: Vector3, vel: Vector3, life: float, ground_y: float) -> float:
	var h := ground_y
	var t := life
	for i in 3:
		# c.y + vel.y t - 15 t² = h
		var disc := vel.y * vel.y + 2.0 * PIECE_G * (c.y - h)
		if disc < 0.0:
			return life
		t = (vel.y + sqrt(disc)) / PIECE_G
		if ground_at.is_valid():
			var p := c + vel * t
			var gh = ground_at.call(Vector3(p.x, c.y, p.z))
			if gh != null:
				h = gh
	return minf(t, life)


func _update_shards(delta: float, step: float) -> void:
	for i in range(_shards.size() - 1, -1, -1):
		var s: Dictionary = _shards[i]
		s.age += delta
		if s.age > s.last:
			s.node.queue_free()
			_shards.remove_at(i)
			continue
		for m in s.mats:
			m.set_shader_parameter("age", s.age)
		for p in s.large:
			var t: float = s.age - p.delay
			if p.burnt or t < 0.0 or t > minf(p.stop, p.end):
				continue
			p.smoke_t += delta
			while p.smoke_t >= step:
				p.smoke_t -= step
				var at: Vector3 = p.c + p.vel * t + Vector3(0, -0.5 * PIECE_G * t * t, 0)
				if s.smoke:
					_trail_puff(p, at)
				if s.burn and _rng.randi() % 32 == 0:
					_fire(at, FIREBALL_TIME, SMALL_FIRE_WIDTH, SMALL_FIRE_M)
					p.burnt = true
					break


## 0x8 without 0x2 (FUN_004182e0): 12 smoke streamers every 30°, 5·scale sideways and 3·scale up,
## g = 30, each trailing puffs until it drops 1 m below the origin; then a 9 s smoke column.
func _streamers_at(pos: Vector3, scale: float) -> void:
	var s := {"pos": pos, "items": [], "t": 0.0}
	for i in 12:
		var a := deg_to_rad(30.0 * i)
		s.items.append(
			{
				"p": pos - Vector3(0, 0.5, 0),
				"v": Vector3(cos(a) * 5.0 * scale, 3.0 * scale, sin(a) * 5.0 * scale),
				"on": true
			}
		)
	_streamers.append(s)


# --- damage smoke (FUN_004d1f90 / FUN_004d20a0) --------------------------------------------------


## Start / stop the damage smoke of a unit: one 0x100 puff per frame at the unit. `at` (Modern IAF's jets, the node's
## frame): the damaged place, where the trail starts: laid every frame up to it, its puffs without their fading in
## (0.15 s: some 35 m behind a jet at 230 m/s).
func set_smoke(node: Node3D, on: bool, at = null) -> void:
	if node == null:
		return
	if on:
		_smokers[node] = 0.0
		if at != null and gpu != null:
			_smoke_at[node] = at
	else:
		_smokers.erase(node)
		_smoke_last.erase(node)
		_smoke_at.erase(node)


func _process(delta: float) -> void:
	var step := 1.0 / PUFF_RATE
	for node in _smokers.keys():
		if not is_instance_valid(node):
			_smokers.erase(node)
			_smoke_last.erase(node)
			_smoke_at.erase(node)
			continue
		if _smoke_at.has(node):
			var from := to_local(node.global_transform * _smoke_at[node])
			if delta > 0.0:
				# The GPU draws a puff the frame after it is laid: this frame's way again, on from here.
				_laid_puffs(from, from * 2.0 - _smoke_last.get(node, from), GROWN_S)
			_smoke_last[node] = from
			continue
		_smokers[node] += delta
		while _smokers[node] >= step:
			_smokers[node] -= step
			var p := to_local(node.global_position)
			if gpu == null or Settings.original_art():
				smoke_puff(p)
				continue
			_laid_puffs(_smoke_last.get(node, p), p)
			_smoke_last[node] = p
	_update_pieces(delta, step)
	_update_shards(delta, step)
	_update_streamers(delta, step)
	_update_clusters(delta)
	_update_water(delta)
	_update_columns(delta)
	_update_puffs(delta)
	_update_bursts(delta)


func _update_pieces(delta: float, step: float) -> void:
	for i in range(_pieces.size() - 1, -1, -1):
		var p: Dictionary = _pieces[i]
		var node: MeshInstance3D = p.node
		p.age += delta
		if p.age < p.delay:
			continue
		node.visible = true
		if p.age > p.life:
			node.queue_free()
			_pieces.remove_at(i)
			continue
		if p.resting:
			continue
		p.vel.y -= PIECE_G * delta
		node.position += p.vel * delta
		node.rotation += p.spin * delta
		var g: float = p.ground_y
		if ground_at.is_valid():
			var h = ground_at.call(node.position)
			if h != null:
				g = h
		if node.position.y <= g and p.rest:
			node.position.y = g
			p.resting = true
			continue
		if node.position.y <= g:
			node.queue_free()
			_pieces.remove_at(i)
			continue
		if p.large:
			p.smoke_t += delta
			while p.smoke_t >= step:
				p.smoke_t -= step
				if p.smoke:
					_trail_puff(p, node.position)
				if p.burn and _rng.randi() % 32 == 0:
					_fire(node.position, FIREBALL_TIME, SMALL_FIRE_WIDTH, SMALL_FIRE_M)
					p.age = p.life + 1.0


func _update_streamers(delta: float, step: float) -> void:
	for i in range(_streamers.size() - 1, -1, -1):
		var s: Dictionary = _streamers[i]
		s.t += delta
		var live := false
		for it in s.items:
			if not it.on:
				continue
			it.v.y -= PIECE_G * delta
			it.p += it.v * delta
			if it.p.y < s.pos.y - 1.0 or s.t > 30.0:
				it.on = false
				continue
			live = true
		while s.t >= step and live:
			s.t -= step
			for it in s.items:
				if it.on:
					_trail_puff(it, it.p)
		if not live:
			_columns.append({"pos": s.pos, "age": 0.0, "n": 33 / (4 - column_detail), "born": 0, "end": 9.0})
			_streamers.remove_at(i)


## 0x800 column (FUN_00417000): puff i is born at i·1.6 s, rises 2.5..5.8 m/s with ±1.5 m/s
## sideways, is visible from 0.3 s to 36/(4 - detail) s, width 12.8 m · (1 + 0.32·age), grey 10..79.
func _update_columns(delta: float) -> void:
	for i in range(_columns.size() - 1, -1, -1):
		var c: Dictionary = _columns[i]
		c.age += delta
		while c.born < c.n and c.age >= c.born * 1.6 and c.born * 1.6 < c.end:
			var v := Vector3(
				(_rng.randi() % 10 - 5) * 0.3, 4.0 + (_rng.randi() % 12 - 5) * 0.3, (_rng.randi() % 10 - 5) * 0.3
			)
			var life := minf(36.0 / (4 - column_detail), c.end - c.born * 1.6)
			_add_puff(
				c.pos, v, life, SMOKE_WIDTH, SMOKE_WIDTH * (1.0 + 0.32 * life), 10 + _rng.randi() % 70, false, 0.3
			)
			c.born += 1
		if c.born >= c.n or c.age >= c.end:
			_columns.remove_at(i)


func _update_puffs(delta: float) -> void:
	var smoke: Array = []
	var fire: Array = []
	for i in range(_puffs.size() - 1, -1, -1):
		var p: Dictionary = _puffs[i]
		p.age += delta
		if p.age >= p.life:
			_puffs.remove_at(i)
			continue
		p.pos += (p.vel + GpuFx.wind) * delta
		if p.age < p.delay:
			continue
		(fire if p.fire else smoke).append(p)
	_fill(_mm_smoke.multimesh, smoke)
	_fill(_mm_fire.multimesh, fire)


func _fill(mm: MultiMesh, list: Array) -> void:
	mm.instance_count = list.size()
	for i in list.size():
		var p: Dictionary = list[i]
		var f: float = p.age / p.life
		mm.set_instance_transform(i, puff_transform(p))
		var g: float = p.grey / 255.0
		var a := 1.0 - f if p.fire else clampf(1.0 - f * f, 0.0, 1.0)
		mm.set_instance_color(i, Color(g, g, g, a) if not p.fire else Color(1, 1, 1, a))


## A puff's billboard: its width at its age, centred on the point (every effect sprite is loaded with the
## centring flag +0x178 = 1, FUN_0058a420; FUN_00410690 then spans ±h about the position).
static func puff_transform(p: Dictionary) -> Transform3D:
	var w: float = lerpf(p.w0, p.w1, p.age / p.life)
	return Transform3D(Basis.from_scale(Vector3(w, w, w)), p.pos)


## Live counts, for tests.
func counts() -> Dictionary:
	return {
		"puffs": _puffs.size(),
		"pieces": _pieces.size(),
		"shards": _shards.size(),
		"columns": _columns.size(),
		"smokers": _smokers.size(),
		"clusters": _clusters.size(),
		"water": _water.size(),
		"bursts": _bursts.size()
	}
