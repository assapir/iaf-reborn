# Detailed effects (Preferences > Graphics > MORE "Particle effects: Detailed", docs/rendering.md §6): a missile's or
# rocket's motor flame and its smoke trail, fed by gpu_fx.gd `trail` with the head of the original's trail
# (trails.gd MISSILE kind) while the motor burns.
#   smoke  one continuous ribbon per trail through the head's recent positions (a point every 1/30 s), facing the
#          camera, shaded as a tube lit by the sun; it widens, meanders, drifts with the wind and fades over LIFE s,
#          and stays after its missile is gone;
#   flame  a short white-hot plume along the flight path at the nozzle, a round glow at least a few pixels wide, and a
#          small orange light, while the trail gets points.
# The motion of the smoke is a closed form of its age in the vertex shader: the CPU only appends points.
# Modern IAF (not original_art, ours): a point every SPACING_M of the way (births spread over the frame), each end-on
# puff spanning the way back to the point before it (so seen down its length the smoke is one plume), the smoke shaded
# with a darker shadow side and lumpier as it ages and breaking up into gaps; the flares' smoke (`point` with flare)
# is the same smoke, thinner and shorter-lived, in its own FLARE_TRAILS ribbons.
extends Node3D

## Smoke lifetime (s).
const LIFE := 20.0
## A new ribbon point every 1/30 s; a point within that moves with the head.
const SPACING := 1.0 / 30.0
## Ribbon points kept per trail (LIFE at 30 Hz; Modern IAF's 10 km of smoke) and trails kept (the oldest goes first):
## missiles' and, apart, flares'.
const MAX_POINTS := 1024
const MAX_TRAILS := 24
const FLARE_TRAILS := 32
## Modern IAF: a point every SPACING_M m of the way. The flares' smoke: lifetime (s) and width (× a missile's).
const SPACING_M := 10.0
const FLARE_LIFE := 6.0
const FLARE_WIDTH := 0.45
## A flare's light (m across, flare_head).
const FLARE_GLOW := 10.0
## Flames drawn at once, and how many of them light their surroundings.
const MAX_FLAMES := 8
const MAX_LIGHTS := 4
## An owner not seen for more than this many frames has burnt out or gone: its flame goes out, its ribbon stays.
const GAP_FRAMES := 2
## The head of the trail is MissileFlareDistance (1 m) behind the tail (player_weapons.gd): the nozzle is there.
const NOZZLE := 1.0
## Flame length / width, glow diameter (m).
const FLAME_LEN := 3.2
const FLAME_W := 0.55
const GLOW_D := 5.0
## The motor's light: its energy, and (Modern IAF) the time it takes to grow to it from ignition, s: the launching
## jet warms gradually as the motor lights.
const LIGHT_ENERGY := 6.0
const LIGHT_RAMP := 0.5

## The real motor's burn (s, boost + sustain) by bdb weapon name, where a public source gives one (docs/rendering.md
## §6): the smoke and flame stop then. Any other homing weapon burns its motor's (Missile.motor_left: the physical
## missile's burn, else its motion's burn).
const MOTOR_BURN := {"AA-8": 4.0, "SA2": 26.5, "SA3": 23.0, "SA5": 104.5, "SA8": 17.0, "Hawk": 26.0}
## A rocket (560) burns the Hydra 70's Mk 66 time: 1.07 s.
const ROCKET_BURN := 1.07

const SMOKE_FORMAT := Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
## A puff's two triangles (UV2 corners).
const PUFF_CORNERS: Array[Vector2] = [
	Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, -1), Vector2(1, 1), Vector2(-1, 1)
]

## Per vertex: VERTEX = the point where it was laid, CUSTOM0 = (unit tangent toward the head, birth time on `now`),
## UV = (side −1 / +1, metres along the trail). The mesh sits at the scene's origin, so model space is the scene
## frame: the global frame moved by the floating origin (terrain_view.gd render_shift), a translation.
## A second surface holds a round puff per point (UV.x = 0, UV2 = its corner −1..1): seen along the trail the flat
## ribbon would show as a hard-edged wedge, so there the puffs take over and the smoke reads as a round plume.
const SMOKE_SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
uniform float now;
uniform float life = 20.0;
uniform vec3 wind = vec3(0.0);
uniform vec3 sun_dir = vec3(0.3, 0.8, 0.5);
uniform vec3 sun_col : source_color = vec3(1.0);
uniform vec3 ambient : source_color = vec3(0.72, 0.78, 0.86);
// Modern IAF's smoke (ours): the shadow side darker, lumpier with age, breaking up; `wscale` its width (a flare's).
uniform bool modern = false;
uniform float wscale = 1.0;
#include "res://shared/terrain/clouds_behind.gdshaderinc"
// The scalars, packed four to a varying (the driver's varying limit): set from the vertex function's locals of the
// same names, read through the defines before fragment().
varying vec4 v_a;
varying vec4 v_b;
varying vec4 v_c;
varying vec3 v_side;
varying vec3 v_view;
varying vec3 v_pos;
varying vec3 v_up;
uniform float min_px = 3.0;
// One puff's opacity: seen end-on many puffs overlap.
uniform float puff_alpha = 0.45;
void vertex() {
	float v_f, v_w, v_x, v_along, v_align, v_cover, v_px, v_near, v_y, v_disc, v_end;
	float age = max(now - CUSTOM0.w, 0.0);
	v_f = clamp(age / life, 0.0, 1.0);
	// The tangent toward the head; a puff's is as long as the way back to the point before it.
	float gap = length(CUSTOM0.xyz);
	vec3 tng = gap > 1e-6 ? CUSTOM0.xyz / gap : vec3(0.0, 0.0, 1.0);
	vec3 cam = INV_VIEW_MATRIX[3].xyz - MODEL_MATRIX[3].xyz;  // the camera in model space
	// 0.6 m at the nozzle, ≈ 10 m after 2 s, ≈ 14 m after 5 s, then spreading on (≈ 18 m at 10 s, ≈ 23 m at 20 s).
	float s = UV.y;
	// The width swells and narrows every ~60 m (points are 8–30 m apart), more as the smoke spreads; the fragment
	// noise draws the smaller puffs.
	float puff = textureLod(noise, vec2(s * 0.005, 0.37), 0.0).r;
	vec3 to_cam0 = normalize(cam - VERTEX);
	// Seen along its length the ribbon is a stack of cross-sections: there no swelling (it shows as rings), and the
	// smoke is softer and fainter.
	float cos_view = abs(dot(tng, to_cam0));
	v_align = smoothstep(0.55, 0.95, cos_view);
	// Within ≈ 30° of the view axis the round puffs fade in and the ribbon out.
	v_end = smoothstep(0.82, 0.97, cos_view);
	v_disc = UV.x == 0.0 ? 1.0 : 0.0;
	float w_far = 0.6 + 12.0 * (1.0 - exp(-age / 1.5)) + 0.5 * age;
	// Up close (within ≈ 250 m of the camera) the smoke takes a real motor's width: 0.35 m at the nozzle, ≈ 2 m
	// after 1 s, ≈ 4 m after 3 s, ≈ 8 m at 20 s; farther off, the wide trail for spotting.
	float w_real = 0.35 + 3.0 * (1.0 - exp(-age / 0.8)) + 0.22 * age;
	v_near = 1.0 - smoothstep(40.0, 250.0, length(cam - VERTEX));
	// Modern IAF: the swelling sets in within 1.5 s and is stronger: no even rod behind the motor.
	float swell = modern ? 1.8 * smoothstep(0.0, 1.5, age) : 1.2 * smoothstep(0.0, 4.0, age);
	float w = mix(w_far, w_real, v_near) * wscale * (1.0 + (puff - 0.5) * swell * (1.0 - v_align));
	// The old trail meanders: slow, smooth drift along the length, growing with the age; warm smoke rises a little.
	vec3 drift = vec3(sin(s * 0.011 + 1.3) + 0.5 * sin(s * 0.031 + 4.0),
		0.6 * sin(s * 0.009 + 2.1) + 0.4,
		sin(s * 0.013 + 0.4) + 0.5 * sin(s * 0.027 + 5.0)) * min(age, 15.0) * 0.3;
	vec3 p = VERTEX + wind * age + drift;
	vec3 to_cam = cam - p;
	vec3 side = cross(tng, to_cam);
	side = length(side) > 1e-4 ? normalize(side) : INV_VIEW_MATRIX[0].xyz;
	v_w = w;
	v_x = UV.x;
	v_y = 0.0;
	v_up = vec3(0.0);
	v_along = s;
	v_side = side;
	v_view = normalize(to_cam);
	// At least MIN_PX wide on screen, so a far trail stays a clear line; below that the alpha thins instead.
	float px = 2.0 * length(to_cam) / (PROJECTION_MATRIX[1][1] * VIEWPORT_SIZE.y);
	float wd = max(w, min_px * px);
	v_cover = w / wd;
	v_px = wd / px;
	VERTEX = p + side * UV.x * 0.5 * wd;
	float v_cap = 0.0;
	if (v_disc > 0.5) {
		// A puff facing the camera, as wide as the smoke; off the view axis it has no area (nothing to draw).
		v_side = INV_VIEW_MATRIX[0].xyz;
		v_up = INV_VIEW_MATRIX[1].xyz;
		v_x = UV2.x;
		v_y = UV2.y;
		float hw = 0.5 * wd * step(1e-3, v_end);
		VERTEX = p + (v_side * UV2.x + v_up * UV2.y) * hw;
		if (modern) {
			// Modern IAF: a capsule from the point back to the one before it (`gap` m along the tangent), drawn in
			// the view's plane: seen down the smoke the puffs join into one plume instead of a row of discs.
			vec2 ax = vec2(dot(-tng, v_side), dot(-tng, v_up)) * gap;
			float l = length(ax);
			vec2 a = l > 1e-4 ? ax / l : vec2(0.0, 1.0);
			vec2 n = vec2(-a.y, a.x);
			float along = UV2.y < 0.0 ? -hw : l + hw;
			vec2 c = a * along + n * UV2.x * hw;
			VERTEX = p + v_side * c.x + v_up * c.y;
			v_side = v_side * n.x + v_up * n.y;
			v_up = cross(v_view, v_side);
			v_y = along / max(hw, 1e-4);
			v_cap = l / max(hw, 1e-4);
		}
	}
	v_pos = VERTEX + MODEL_MATRIX[3].xyz;  // global
	v_a = vec4(v_f, v_w, v_x, v_along);
	v_b = vec4(v_align, v_cover, v_px, v_near);
	v_c = vec4(v_y, v_disc, v_end, v_cap);
}
#define v_f v_a.x
#define v_w v_a.y
#define v_x v_a.z
#define v_along v_a.w
#define v_align v_b.x
#define v_cover v_b.y
#define v_px v_b.z
#define v_near v_b.w
#define v_y v_c.x
#define v_disc v_c.y
#define v_end v_c.z
#define v_cap v_c.w
void fragment() {
	float x = v_x;
	// The distance from the smoke's centre line (a ribbon) or centre (a puff; a capsule's axis, v_cap half widths
	// long), 0..1.
	float ys = v_disc > 0.5 ? sign(v_y) * max(max(-v_y, v_y - v_cap), 0.0) : v_y;
	float r = length(vec2(x, ys));
	// The noise in metres along and across the smoke, slowly churning with the age.
	vec2 m = vec2(v_along + v_y * 0.5 * v_w, x * 0.5 * v_w);
	float n1 = texture(noise, m * 0.02 + vec2(0.0, v_f * 0.15)).r;
	float n2 = texture(noise, m * 0.07 + vec2(v_f * 0.3, 0.0)).g;
	// Up close a third, sub-metre octave churns faster: the turbulent edge of a young column.
	float n3 = texture(noise, m * 0.9 + vec2(0.31 + v_f * 12.0, 0.57 - v_f * 6.0)).r;
	float n = smoothstep(0.2, 0.8, mix(n1 * 0.6 + n2 * 0.4, n1 * 0.25 + n2 * 0.3 + n3 * 0.45, v_near));
	// Billowing edges: the noise eats the sides, more as the smoke ages.
	// A trail only a few pixels wide keeps a plain soft profile: eroding it would break the line.
	// Seen along its length the noise would stack into rings: there the smoke is a plain soft cone.
	float erode = (0.7 + 1.6 * v_f + 1.4 * v_near) * smoothstep(3.0, 12.0, v_px) * (1.0 - v_align);
	n = mix(n, 0.6, v_align);
	// Up close the edge is wider and softer: no hard line where the card ends.
	float shape = smoothstep(1.0, mix(mix(0.35, -0.1, v_near), -0.3, v_align), r + (0.5 - n) * erode);
	// A puff is a soft ball: its edge fades over most of its radius, broken a little by the noise.
	shape = mix(shape, smoothstep(1.0, 0.0, r + (0.5 - n) * 0.35), v_disc);
	if (shape <= 0.0) { discard; }
	float depth = sqrt(max(1.0 - r * r, 0.0));
	// A tube's normal across the ribbon (a ball's on a puff), bumped by the noise.
	vec3 out_dir = v_side * x + v_up * ys;
	vec3 nrm = normalize(out_dir + v_view * (depth + 0.2) + v_side * (n2 - 0.5) * 0.8);
	vec3 sun = normalize(sun_dir);
	float lit = clamp(dot(nrm, sun) * 0.6 + 0.4, 0.0, 1.0);
	// Thin smoke lights up looking toward the sun (forward scattering).
	float fwd = pow(max(dot(-v_view, sun), 0.0), 8.0) * (1.0 - depth * 0.6);
	// White smoke scatters light many times: its shadow side stays bright (at least 55 % of the sunlit side), with
	// the sky's light on top; the sun's colour warms the sun side and its rim, most looking toward the sun.
	float rim = pow(1.0 - depth, 2.0) * max(dot(out_dir / max(r, 1e-3), sun), 0.0);
	// Modern IAF: the shadow side down to 30 % of the sunlit side (dense white smoke in a low sun), the billows'
	// light and shade twice as strong.
	float shadow = modern ? 0.3 : 0.55;
	vec3 col = (sun_col * (shadow + (1.0 - shadow) * lit) + ambient * 0.45) * (modern ? 0.76 + 0.48 * n : 0.88 + 0.24 * n)
		+ sun_col * (fwd * 0.9 + rim * 0.5);
	// At least as bright as the original's flat white trail (for spotting a launch at dusk), keeping the hue.
	// Up close the floor drops to 0.7: the tube's shading and the noise show instead of a flat white. Modern IAF lifts
	// the whole smoke by its sunlit side's brightness, so the shadow side stays darker.
	// Beyond ≈ 250 m (v_near 0) the floor stays per pixel, as in the 1998 game's: a far trail spots as a bright band.
	float lum = mix(dot(col, vec3(0.3, 0.59, 0.11)), dot(sun_col + ambient * 0.45, vec3(0.3, 0.59, 0.11)),
		modern ? v_near : 0.0);
	col *= max(1.0, mix(0.95, 0.7, v_near) / max(lum, 1e-3));
	// Spreading smoke thins out, but stays a dense band.
	float thin = clamp(pow(2.0 / v_w, 0.3), 0.55, 1.0);
	// The trail's first metres fade in: seen end-on its square start would show as a flat disc.
	// The newest smoke (the nozzle's first ≈ 2 ms, inside the flame) fades in.
	float fade = smoothstep(0.0, 0.0001, v_f) * (1.0 - smoothstep(0.5, 1.0, v_f)) * smoothstep(0.0, 10.0, v_along);
	// Up close the smoke is translucent by the path through it (its chord, from the width): thin wisps at the
	// nozzle, denser as it grows (never below 60 %: a young trail reads at a glance); within a few metres of the
	// camera it fades out, so the eye never sits in a white card, and seen along its length from near it thins too.
	float chord = v_w * depth;
	float dens = mix(1.0, max(1.0 - exp(-chord * 2.5), 0.6) * (1.0 - 0.5 * v_align), v_near);
	// Modern IAF: old smoke breaks up into lumps and gaps along its length.
	float age = v_f * life;
	float lumps = smoothstep(0.28, 0.62, texture(noise, vec2(v_along * 0.0045, 0.71 + v_f * 0.04)).r);
	dens *= modern ? mix(1.0, lumps, smoothstep(0.4, 5.0, age) * 0.85) : 1.0;
	float cam_d = length(v_pos - CAMERA_POSITION_WORLD);
	float near_fade = smoothstep(0.5, 1.5 + v_w, cam_d);
	ALBEDO = clouds_mix(SCREEN_UV, VIEWPORT_SIZE, cam_d, col);
	ALPHA = clamp(shape * mix(0.75, 1.0, depth) * (0.65 + 0.7 * n) * thin * fade * v_cover
		* (1.0 - 0.15 * v_align) * dens * near_fade
		* mix(1.0 - 0.9 * v_end, puff_alpha * v_end, v_disc), 0.0, 1.0);
}
"""

## The flame (halo = false): a plume along the node's +Z (its length = the Z scale, its width = the X scale), facing
## the camera around that axis, from the nozzle (the origin). The glow (halo = true): a round sprite at the nozzle,
## its diameter the X scale, at least `min_px` pixels.
const FLAME_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform bool halo = false;
uniform float min_px = 12.0;
#include "res://shared/terrain/clouds_behind.gdshaderinc"
varying vec2 v_uv;
varying float v_dist;
varying float v_end_on;
varying float v_gain;
void vertex() {
	vec3 c = MODEL_MATRIX[3].xyz;
	vec3 ax = MODEL_MATRIX[2].xyz;
	float len = length(ax);
	vec3 a = ax / max(len, 1e-4);
	float wid = length(MODEL_MATRIX[0].xyz);
	vec3 to_cam = INV_VIEW_MATRIX[3].xyz - c;
	float d = length(to_cam);
	v_dist = d;
	// Looking into the nozzle (from behind the missile) the plume is short and the glow strongest.
	v_end_on = max(dot(-a, to_cam / max(d, 1e-3)), 0.0);
	float flick = 0.88 + 0.12 * sin(TIME * 63.0 + c.x * 0.7) * sin(TIME * 41.0 + c.z * 0.9);
	v_uv = UV;
	vec3 p;
	if (halo) {
		// At least min_px wide on screen: a far motor is still a bright point.
		float px = 2.0 * d / (PROJECTION_MATRIX[1][1] * VIEWPORT_SIZE.y);
		// Up close (within ≈ 15 m) a quarter of its size: a chase camera sees a bright nozzle, not a white blob.
		float w = wid * mix(0.25, 1.0, smoothstep(15.0, 150.0, d));
		float size = max(w, min_px * px);
		v_gain = flick * clamp(w / size, 0.35, 1.0);
		p = c + (INV_VIEW_MATRIX[0].xyz * (UV.x - 0.5) + INV_VIEW_MATRIX[1].xyz * (0.5 - UV.y)) * size;
	} else {
		vec3 side = cross(a, to_cam);
		side = length(side) > 1e-4 ? normalize(side) : INV_VIEW_MATRIX[0].xyz;
		v_gain = flick;
		p = c + a * (UV.y * 1.15 - 0.15) * len * flick + side * (UV.x - 0.5) * wid;
	}
	POSITION = PROJECTION_MATRIX * (VIEW_MATRIX * vec4(p, 1.0));
}
void fragment() {
	vec3 col;
	if (halo) {
		float r2 = dot(v_uv - 0.5, v_uv - 0.5) * 4.0;
		float g = exp(-r2 * 70.0) * 5.0 + exp(-r2 * 14.0) * 1.1 + exp(-r2 * 4.0) * 0.25;
		col = mix(vec3(1.0, 0.62, 0.3), vec3(1.0, 0.9, 0.75), exp(-r2 * 30.0)) * g * v_gain * (0.6 + 0.6 * v_end_on);
	} else {
		float x = (v_uv.x - 0.5) * 2.0;
		float t = clamp((v_uv.y * 1.15 - 0.15), 0.0, 1.0);
		// A teardrop: widest a little behind the nozzle, closing to a point at the tip.
		float r = 0.55 * sqrt(1.0 - t) * (0.6 + 0.4 * smoothstep(0.0, 0.12, t)) + 0.02;
		float core = exp(-x * x / (r * r)) * smoothstep(1.0, 0.55, t) * smoothstep(-0.15, 0.0, v_uv.y * 1.15 - 0.15);
		vec3 hot = vec3(1.0, 0.93, 0.8) * 7.0;
		vec3 tip = vec3(1.0, 0.42, 0.08) * 2.2;
		col = mix(hot, tip, smoothstep(0.08, 0.75, t)) * core * v_gain * (1.0 - 0.6 * v_end_on);
	}
	ALBEDO = col * clouds_through(SCREEN_UV, VIEWPORT_SIZE, v_dist);
	ALPHA = 1.0;
}
"""

## Trails: {mi, mesh, pts: PackedVector3Array (one per point), born: PackedFloat64Array, along, verts, custom, uvs;
## the puffs' pverts, pcustom, puvs, puv2 (6 vertices per point)}.
var _trails: Array = []
## owner key -> {trail, frame}
var _owners := {}
var _frame := 0
var _now := 0.0
var _smoke_mat: ShaderMaterial
## The flares' smoke (Modern IAF): the smoke shader, thinner and shorter-lived.
var _flare_mat: ShaderMaterial
## Modern IAF's smoke (not original_art): points by the way flown, the modern shading.
var _modern := false
var _flame_mat: ShaderMaterial
var _glow_mat: ShaderMaterial
## The flame pool: {root, flame, glow, light}.
var _flames: Array = []
var _sun: DirectionalLight3D
## gpu_fx.gd (its noise texture and wind), loaded at run time: it preloads this script.
var _gpu_fx: GDScript


func _ready() -> void:
	var s := Shader.new()
	s.code = SMOKE_SHADER
	_smoke_mat = ShaderMaterial.new()
	_smoke_mat.shader = s
	_gpu_fx = load("res://shared/mission/gpu_fx.gd")
	_smoke_mat.set_shader_parameter("noise", _gpu_fx.noise_texture())
	_smoke_mat.set_shader_parameter("life", LIFE)
	_modern = not Settings.original_art()
	_smoke_mat.set_shader_parameter("modern", _modern)
	_flare_mat = _smoke_mat.duplicate()
	_flare_mat.set_shader_parameter("life", FLARE_LIFE)
	_flare_mat.set_shader_parameter("wscale", FLARE_WIDTH)
	var fs := Shader.new()
	fs.code = FLAME_SHADER
	_flame_mat = ShaderMaterial.new()
	_flame_mat.shader = fs
	_flame_mat.render_priority = 1  # after the smoke: it glows through it
	_glow_mat = _flame_mat.duplicate()
	_glow_mat.set_shader_parameter("halo", true)
	for i in MAX_FLAMES:
		_flames.append(_make_flame(i < MAX_LIGHTS))
	_sun = get_viewport().find_child("Sun", true, false) as DirectionalLight3D


func _make_flame(lit: bool) -> Dictionary:
	var root := Node3D.new()
	root.visible = false
	add_child(root)
	var f := {"root": root}
	for k in ["flame", "glow"]:
		var q := QuadMesh.new()
		q.material = _flame_mat if k == "flame" else _glow_mat
		var mi := MeshInstance3D.new()
		mi.mesh = q
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.extra_cull_margin = 50.0
		root.add_child(mi)
		f[k] = mi
	f.flame.scale = Vector3(FLAME_W, 1.0, FLAME_LEN)
	f.glow.scale = Vector3(GLOW_D, GLOW_D, 1.0)
	if lit:
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.62, 0.3)
		l.light_energy = LIGHT_ENERGY
		l.omni_range = 25.0
		l.shadow_enabled = false
		l.light_specular = 0.3
		l.add_to_group("scenery_lit")  # lights the buildings per pixel (scenery.gd LIT_GROUP)
		root.add_child(l)
		f.light = l
	return f


## The trail head of `key` (a missile, a rocket) is at `pos` this frame: its motor burns. `flare`: a burning flare's
## smoke (Modern IAF; no flame: decoy_fx.gd draws the flare).
func point(key, pos: Vector3, flare := false) -> void:
	var o: Dictionary = _owners.get(key, {})
	var tr = o.get("trail")
	if tr == null or _frame - int(o.frame) > GAP_FRAMES or not _trails.has(tr):
		tr = _new_trail(flare)
	var n: int = tr.pts.size()
	if _modern and n >= 2:
		_lay(tr, pos)
	elif n <= 1 or _now - tr.born[n - 1] >= SPACING * 0.99:
		_append(tr, pos)
	else:
		_move_head(tr, pos)
	# Drawn now, whichever node runs first this frame: the smoke and flame stay on the missile.
	if tr.pts.size() >= 2:
		_rebuild(tr)
	var f = o.get("flame")
	if f == null and not flare:
		f = _free_flame()
	if f != null:
		_place_flame(f, tr)
	_owners[key] = {"trail": tr, "frame": _frame, "flame": f}


func _free_flame():
	var used := {}
	for o in _owners.values():
		if o.get("flame") != null:
			used[o.flame] = true
	for f in _flames:
		if not used.has(f):
			return f
	return null


## Modern IAF: a burning flare's light, the motor glow's halo FLARE_GLOW m across (at least its `min_px` wide), for
## decoy_fx.gd to place on the flare and free when it burns out.
func flare_head() -> MeshInstance3D:
	var q := QuadMesh.new()
	q.material = _glow_mat
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 50.0
	mi.scale = Vector3(FLARE_GLOW, FLARE_GLOW, 1.0)
	return mi


## Whether the motor of weapon `name` still burns at `age` s after launch; `motion_left` = its motion's time left.
static func burning(name: String, age: float, motion_left: float) -> bool:
	return age < float(MOTOR_BURN[name]) if MOTOR_BURN.has(name) else motion_left > 0.0


func _new_trail(flare := false) -> Dictionary:
	var same := _trails.filter(func(t): return t.flare == flare)
	if same.size() >= (FLARE_TRAILS if flare else MAX_TRAILS):
		var old: Dictionary = same[0]
		_trails.erase(old)
		old.mi.queue_free()
	var mesh := ArrayMesh.new()
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The shader moves the points (wind, drift, width): up to ≈ 100 m from where they were laid.
	mi.extra_cull_margin = 200.0
	add_child(mi)
	var tr := {
		"mi": mi,
		"mesh": mesh,
		"flare": flare,
		"life": FLARE_LIFE if flare else LIFE,
		"mat": _flare_mat if flare else _smoke_mat,
		"pts": PackedVector3Array(),
		"born": PackedFloat64Array(),
		"along": 0.0,
		"t0": _now,
		"verts": PackedVector3Array(),
		"custom": PackedFloat32Array(),
		"uvs": PackedVector2Array(),
		"pverts": PackedVector3Array(),
		"pcustom": PackedFloat32Array(),
		"puvs": PackedVector2Array(),
		"puv2": PackedVector2Array(),
	}
	_trails.append(tr)
	return tr


## Modern IAF: the head moved to `pos`; points laid every SPACING_M of the way since the last one laid, their births
## spread over the frame by the way, the newest following the head.
func _lay(tr: Dictionary, pos: Vector3) -> void:
	var n: int = tr.pts.size()
	var prev: Vector3 = tr.pts[n - 2]
	var tp: float = tr.born[n - 2]
	var d := prev.distance_to(pos)
	var k := 1
	while d > SPACING_M * k:
		var f := SPACING_M * k / d
		if k == 1:
			_move_head(tr, prev.lerp(pos, f))
			_set_born(tr, tr.pts.size() - 1, lerpf(tp, _now, f))
		else:
			_append(tr, prev.lerp(pos, f), lerpf(tp, _now, f))
		k += 1
	if k == 1:
		_move_head(tr, pos)
	else:
		_append(tr, pos)


func _set_born(tr: Dictionary, i: int, b: float) -> void:
	tr.born[i] = b
	for v in range(2 * i, 2 * i + 2):
		tr.custom[v * 4 + 3] = b
	for v in range(6 * i, 6 * i + 6):
		tr.pcustom[v * 4 + 3] = b


## A new point: two vertices (both sides) at `pos`, tangent from the previous point, born at `born` (now).
func _append(tr: Dictionary, pos: Vector3, born := -1.0) -> void:
	if born < 0.0:
		born = _now
	var n: int = tr.pts.size()
	if n >= MAX_POINTS:
		var drop := 64
		tr.pts = tr.pts.slice(drop)
		tr.born = tr.born.slice(drop)
		tr.verts = tr.verts.slice(2 * drop)
		tr.uvs = tr.uvs.slice(2 * drop)
		tr.custom = tr.custom.slice(8 * drop)
		tr.pverts = tr.pverts.slice(6 * drop)
		tr.puvs = tr.puvs.slice(6 * drop)
		tr.puv2 = tr.puv2.slice(6 * drop)
		tr.pcustom = tr.pcustom.slice(24 * drop)
		n -= drop
	var t := Vector3.FORWARD
	var gap := 0.0
	if n > 0:
		var d: Vector3 = pos - tr.pts[n - 1]
		gap = d.length()
		tr.along += gap
		t = d.normalized() if gap > 1e-4 else _tangent(tr, n - 1)
	tr.pts.append(pos)
	tr.born.append(born)
	# A puff's tangent is as long as the way back to the point before (its capsule, Modern IAF).
	var pt := t * maxf(gap, 0.001)
	for side in [-1.0, 1.0]:
		tr.verts.append(pos)
		tr.uvs.append(Vector2(side, tr.along))
		tr.custom.append_array([t.x, t.y, t.z, born])
	for c in PUFF_CORNERS:
		tr.pverts.append(pos)
		tr.puvs.append(Vector2(0.0, tr.along))
		tr.puv2.append(c)
		tr.pcustom.append_array([pt.x, pt.y, pt.z, born])
	if n == 1:  # the first point takes the first segment's direction
		for k in 2:
			for c in 3:
				tr.custom[k * 4 + c] = t[c]
		for k in 6:
			for c in 3:
				tr.pcustom[k * 4 + c] = t[c] * 0.001


## The newest point follows the head until the next one is laid.
func _move_head(tr: Dictionary, pos: Vector3) -> void:
	var n: int = tr.pts.size()
	var d: Vector3 = pos - tr.pts[n - 2]
	var t := d.normalized() if d.length() > 1e-4 else _tangent(tr, n - 1)
	tr.along = tr.uvs[2 * (n - 2)].y + d.length()
	tr.pts[n - 1] = pos
	for k in 2:
		var v := 2 * (n - 1) + k
		tr.verts[v] = pos
		tr.uvs[v] = Vector2(tr.uvs[v].x, tr.along)
		for c in 3:
			tr.custom[v * 4 + c] = t[c]
	var pt := t * maxf(d.length(), 0.001)
	for k in 6:
		var v := 6 * (n - 1) + k
		tr.pverts[v] = pos
		tr.puvs[v] = Vector2(0.0, tr.along)
		for c in 3:
			tr.pcustom[v * 4 + c] = pt[c]


func _tangent(tr: Dictionary, i: int) -> Vector3:
	return Vector3(tr.custom[8 * i], tr.custom[8 * i + 1], tr.custom[8 * i + 2])


## Live counts, for tests: ribbons, their points, lit flames.
func counts() -> Dictionary:
	var n := 0
	for tr in _trails:
		n += tr.pts.size()
	var f := 0
	for fl in _flames:
		f += 1 if fl.root.visible else 0
	return {"ribbons": _trails.size(), "points": n, "flames": f}


func _process(delta: float) -> void:
	_now += delta
	_frame += 1
	_set_smoke("now", _now)
	_set_smoke("wind", _gpu_fx.wind)
	if _sun != null and is_instance_valid(_sun):
		_set_smoke("sun_dir", _sun.global_basis.z)
		# The sun's colour at full strength while it is up: the time of day dims the light colour toward dusk (the
		# original's pre-lighting of the ground), but sunlit smoke facing a low sun still glows warm.
		var c: Color = _sun.light_color * minf(_sun.light_energy, 1.5)
		var peak := maxf(maxf(c.r, c.g), maxf(c.b, 1e-3))
		var up := clampf(_sun.global_basis.z.y * 10.0 + 0.5, 0.0, 1.0)
		_set_smoke("sun_col", c * lerpf(1.0, maxf(peak, 0.9) / peak, up))
		var env := get_world_3d().environment
		if env != null:
			# The sky light on the smoke: the gradient sky's colours, which the time of day sets (terrain_view.gd,
			# docs/rendering.md §4); another sky (atmospheric) gives its haze colour.
			var sky = env.sky.sky_material if env.sky != null else null
			var amb: Color = (
				sky.sky_top_color.lerp(sky.sky_horizon_color, 0.5)
				if sky is ProceduralSkyMaterial
				else env.fog_light_color
			)
			_set_smoke("ambient", amb)
	for i in range(_trails.size() - 1, -1, -1):
		var tr: Dictionary = _trails[i]
		if tr.born.is_empty() or _now - tr.born[tr.born.size() - 1] > tr.life:
			tr.mi.queue_free()
			_trails.remove_at(i)
	# Burnt out or gone (no point last frame): the flame goes out; the owner is forgotten after GAP_FRAMES.
	for k in _owners.keys():
		var o: Dictionary = _owners[k]
		var gap := _frame - int(o.frame)
		if gap > 1 and o.flame != null:
			o.flame.root.visible = false
			o.flame = null
		if gap > GAP_FRAMES or not _trails.has(o.trail):
			_owners.erase(k)


func _set_smoke(param: String, value) -> void:
	_smoke_mat.set_shader_parameter(param, value)
	_flare_mat.set_shader_parameter(param, value)


func _place_flame(f: Dictionary, tr: Dictionary) -> void:
	var n: int = tr.pts.size()
	if n < 2:
		return
	var back: Vector3 = -_tangent(tr, n - 1)
	var nozzle: Vector3 = tr.pts[n - 1] - back * NOZZLE
	f.root.visible = true
	if f.has("light") and _modern:
		f.light.light_energy = LIGHT_ENERGY * smoothstep(0.0, LIGHT_RAMP, _now - float(tr.t0))
	# In this node's frame, the scene's (the points').
	f.root.transform = Transform3D(
		Basis.looking_at(-back, Vector3.UP if absf(back.y) < 0.99 else Vector3.RIGHT), nozzle
	)


func _rebuild(tr: Dictionary) -> void:
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = tr.verts
	arr[Mesh.ARRAY_TEX_UV] = tr.uvs
	arr[Mesh.ARRAY_CUSTOM0] = tr.custom
	tr.mesh.clear_surfaces()
	tr.mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLE_STRIP, arr, [], {}, SMOKE_FORMAT)
	var puffs := []
	puffs.resize(Mesh.ARRAY_MAX)
	puffs[Mesh.ARRAY_VERTEX] = tr.pverts
	puffs[Mesh.ARRAY_TEX_UV] = tr.puvs
	puffs[Mesh.ARRAY_TEX_UV2] = tr.puv2
	puffs[Mesh.ARRAY_CUSTOM0] = tr.pcustom
	tr.mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, puffs, [], {}, SMOKE_FORMAT)
	tr.mesh.surface_set_material(0, tr.mat)
	tr.mesh.surface_set_material(1, tr.mat)


## Draws the smoke and flame materials once, too small to see, under `parent` (damage_effects.gd `warm_up`'s node in
## front of the camera, freed with the loading screen): the first missile in flight compiles no shader.
func warm_up(parent: Node3D) -> void:
	var n := Node3D.new()
	n.name = "MissileFxWarmUp"
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3.ZERO, Vector3(0.001, 0, 0), Vector3(0, 0.001, 0)])
	arr[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])
	var c := PackedFloat32Array()
	c.resize(12)
	arr[Mesh.ARRAY_CUSTOM0] = c
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLE_STRIP, arr, [], {}, SMOKE_FORMAT)
	arr[Mesh.ARRAY_TEX_UV2] = arr[Mesh.ARRAY_TEX_UV]  # the puffs' vertex format
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, SMOKE_FORMAT)
	m.surface_set_material(0, _smoke_mat)
	m.surface_set_material(1, _smoke_mat)
	var meshes: Array = [m]
	for mat in [_flame_mat, _glow_mat]:
		var q := QuadMesh.new()
		q.size = Vector2.ONE * 0.001
		q.material = mat
		meshes.append(q)
	for mesh in meshes:
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.position = Vector3(0.0, 0.0, -0.5)
		mi.scale = Vector3.ONE * 0.001
		n.add_child(mi)
	parent.add_child(n)
