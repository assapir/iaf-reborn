# Detailed effects (Preferences > Graphics > MORE "Particle effects: Detailed", docs/rendering.md §6): a missile's or
# rocket's motor flame and its smoke trail, fed by gpu_fx.gd `trail` with the head of the original's trail
# (trails.gd MISSILE kind) while the motor burns.
#   smoke  one continuous ribbon per trail through the head's recent positions (a point every 1/30 s), facing the
#          camera, shaded as a tube lit by the sun; it widens, meanders, drifts with the wind and fades over LIFE s,
#          and stays after its missile is gone;
#   flame  a short white-hot plume along the flight path at the nozzle, a round glow at least a few pixels wide, and a
#          small orange light, while the trail gets points.
# The motion of the smoke is a closed form of its age in the vertex shader: the CPU only appends points, in Rust
# (IafSmoke, crates/iaf-avionics/src/smoke.rs): the heads given in a frame are laid at its end in one call (`_flush`),
# and this uploads the arrays it gives back.
# Modern IAF (not original_art, ours): a point every SPACING_M of the way (births spread over the frame), each end-on
# puff spanning the way back to the point before it (so seen down its length the smoke is one plume), the smoke shaded
# with a darker shadow side and lumpier as it ages and breaking up into gaps; the flares' smoke (`point` with flare)
# is the same smoke, thinner and shorter-lived, in its own FLARE_TRAILS ribbons.
extends Node3D

const ShaderWarmup := preload("res://shared/util/shader_warmup.gd")

## Smoke lifetime (s).
const LIFE := 20.0
## The points' spacing (a point every 1/30 s; Modern IAF's every 10 m of the way) and the 1,024 kept per trail are
## smoke.rs's (SPACING, SPACING_M, MAX_POINTS). Trails kept (the oldest goes first): missiles' and, apart, flares'.
const MAX_TRAILS := 24
## Modern IAF: missiles' trails kept for the prologue's peak (campaign-plan.md §13.2: 49 ballistic missiles and
## interceptors in the sky at once, each trail kept LIFE s after its last point).
const MODERN_TRAILS := 64
const FLARE_TRAILS := 32
## The flares' smoke: lifetime (s) and width (× a missile's).
const FLARE_LIFE := 6.0
const FLARE_WIDTH := 0.45
## A flare's light (m across, flare_head).
const FLARE_GLOW := 10.0
## Flames drawn at once, and how many of them light their surroundings.
const MAX_FLAMES := 8
const MAX_LIGHTS := 4
## Modern IAF: flames for an air-defence fight's interceptors (campaign-plan.md §16.6: 10–20 at once, and more).
const MODERN_FLAMES := 48
## Modern IAF: a flame sized by its missile's diameter (IafFx.flame) shows its glow at least FLAME_PX pixels wide (the
## footage's motors "streaked comet-like" across a city; inferred).
const FLAME_PX := 20.0
## Modern IAF: the smoke's least daylight share at night (the moon, the stars and the towns' light on it; inferred:
## night photos of the salvos show the trails, AP via KSAT, campaign-plan.md §16.3).
const NIGHT_FLOOR := 0.2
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

## Per vertex: VERTEX = the point where it was laid, CUSTOM0 = (unit tangent toward the head, birth time on `now`),
## UV = (side −1 / +1, metres along the trail). The mesh sits at the scene's origin, so model space is the scene
## frame: the global frame moved by the floating origin (terrain_view.gd render_shift), a translation.
## A second surface holds a round puff per point (UV.x = 0, UV2 = its corner −1..1): seen along the trail the flat
## ribbon would show as a hard-edged wedge, so there the puffs take over and the smoke reads as a round plume.
const SMOKE_SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform float now;
uniform float life = 20.0;
uniform vec3 wind = vec3(0.0);
uniform vec3 sun_dir = vec3(0.3, 0.8, 0.5);
uniform vec3 sun_col : source_color = vec3(1.0);
uniform vec3 ambient : source_color = vec3(0.72, 0.78, 0.86);
// Modern IAF's smoke (ours): the shadow side darker, lumpier with age, breaking up; `wscale` its width (a flare's).
uniform bool modern = false;
uniform float wscale = 1.0;
// Modern IAF: the daylight's share (1 by day, NIGHT_FLOOR at night): the smoke's brightness floor goes with it, so at
// night only what lights the smoke shows it. The motor lights the newest smoke: HOT_TIME s of it glows its colour.
uniform float day = 1.0;
uniform float hot_time = 1.2;
// Modern IAF: up to four intercepts' light pulses (damage_effects.gd): xyz the burst (world), w its light's energy;
// `flash_reach` their reaches (m). They light the smoke near them orange.
uniform vec4 flashes[4];
uniform vec4 flash_reach = vec4(1.0);
uniform vec3 hot_col : source_color = vec3(1.0, 0.55, 0.22);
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
// Metres per pixel at 1 m from the camera (2 tan(fov / 2) / the view's height), set each frame (`px_per_m`); 0: from
// the projection (that gave far too small a pixel in the game's renders, so a far trail fell under its least width).
uniform float px_m = 0.0;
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
	float px = px_m > 0.0 ? length(to_cam) * px_m : 2.0 * length(to_cam) / (PROJECTION_MATRIX[1][1] * VIEWPORT_SIZE.y);
	float wd = max(w, min_px * px);
	if (modern) {
		// Puffs join into one plume only where they overlap: where the points stand further apart on the screen than
		// the smoke is wide (near the nozzle), their round ends doubled up as the rungs of a ladder. There the ribbon
		// stays. 10 m: the points' spacing (smoke.rs SPACING_M).
		float apart = 10.0 * sqrt(max(1.0 - cos_view * cos_view, 0.0)) / max(0.5 * wd, 1e-3);
		v_end *= 1.0 - smoothstep(0.5, 1.5, apart);
	}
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
	if (modern) {
		// Up close: smooth billows of a metre or two. The finest octave cut the smoke into flakes there.
		float b = texture(noise, m * 0.16 + vec2(0.31 + v_f * 2.0, 0.57 - v_f)).r;
		float c = texture(noise, m * 0.45 + vec2(0.13 - v_f * 3.0, 0.29 + v_f * 4.0)).r;
		n = mix(n, smoothstep(0.2, 0.8, n1 * 0.3 + b * 0.45 + c * 0.25), v_near);
	}
	// Billowing edges: the noise eats the sides, more as the smoke ages.
	// A trail only a few pixels wide keeps a plain soft profile: eroding it would break the line.
	// Seen along its length the noise would stack into rings: there the smoke is a plain soft cone.
	float erode = (0.7 + 1.6 * v_f + 1.4 * v_near) * smoothstep(3.0, 12.0, v_px) * (1.0 - v_align);
	n = mix(n, 0.6, v_align);
	// Up close the edge is wider and softer: no hard line where the card ends.
	float shape = smoothstep(1.0, mix(mix(0.35, -0.1, v_near), -0.3, v_align), r + (0.5 - n) * erode);
	// A puff is a soft ball: its edge fades over most of its radius, broken a little by the noise.
	shape = mix(shape, smoothstep(1.0, 0.0, r + (0.5 - n) * 0.35), v_disc);
	if (modern && v_disc < 0.5) {
		// Up close the edge thins out over the whole radius, the billows bending it: no cut-out holes, no hard rim.
		float e = clamp(1.0 - r * r, 0.0, 1.0);
		shape = mix(shape, e * smoothstep(0.0, 1.0, e * 1.6 + (n - 0.5) * 1.1), v_near * (1.0 - v_align));
	}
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
	col *= max(1.0, mix(0.95, 0.7, v_near) * (modern ? day : 1.0) / max(lum, 1e-3));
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
	// A trail only a few pixels wide stays whole: its lumps would show as dashes.
	dens *= modern ? mix(1.0, lumps, smoothstep(0.4, 5.0, age) * 0.85 * smoothstep(3.0, 12.0, v_px)) : 1.0;
	// Modern IAF: the motor's light on its newest smoke, fading behind it (the footage's glowing heads at night).
	float hot = modern ? exp(-age / hot_time) : 0.0;
	col += hot_col * hot * 4.0;
	if (modern) {
		for (int i = 0; i < 4; i++) {
			vec3 dv = v_pos - flashes[i].xyz;
			float q = dot(dv, dv) / max(flash_reach[i] * flash_reach[i], 1.0);
			col += vec3(1.0, 0.62, 0.3) * flashes[i].w * 0.04 / (1.0 + 25.0 * q);
		}
	}
	dens = max(dens, hot);
	float cam_d = length(v_pos - CAMERA_POSITION_WORLD);
	float near_fade = smoothstep(0.5, 1.5 + v_w, cam_d);
	float puff_a = puff_alpha;
	if (modern) {
		// Twice as far, so no card shows where the smoke passes the camera.
		near_fade = smoothstep(1.0, 3.0 + 2.0 * v_w, cam_d);
		// The puffs that overlap here thin each other: together as dense as one plume, its edge still soft.
		puff_a = 1.0 - pow(0.12, 1.0 / (1.0 + 2.0 / (v_cap + 0.15)));
		// It fades into the ground, a jet or a building over up to 3 m in place of a cut line.
		vec4 q = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, texture(depth_tex, SCREEN_UV).r, 1.0);
		near_fade *= smoothstep(0.0, clamp(0.5 * v_w, 0.3, 3.0), VERTEX.z - q.z / q.w);
	}
	ALBEDO = clouds_mix(SCREEN_UV, VIEWPORT_SIZE, cam_d, col);
	ALPHA = clamp(shape * mix(0.75, 1.0, depth) * (0.65 + 0.7 * n) * thin * fade * max(v_cover, hot)
		* (1.0 - 0.15 * v_align) * dens * near_fade
		* mix(1.0 - 0.9 * v_end, puff_a * v_end, v_disc), 0.0, 1.0);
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
// As the smoke's `px_m`: a far glow keeps its least size in pixels.
uniform float px_m = 0.0;
// Per node (Modern IAF's intercepts, re-entries, nozzles): the brightness, and a larger least size in pixels.
instance uniform float gain = 1.0;
instance uniform float px_floor = 0.0;
// A glow's colour over its own (Modern IAF's exo sphere's blue-pink); white keeps it.
instance uniform vec3 tint = vec3(1.0);
#include "res://shared/terrain/clouds_behind.gdshaderinc"
varying vec2 v_uv;
varying float v_dist;
varying float v_end_on;
varying float v_gain;
// A glow held at its least size (px_floor) far off: 1 when its own size is under a pixel; its core widens with it.
varying float v_far;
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
		float px = px_m > 0.0 ? d * px_m : 2.0 * d / (PROJECTION_MATRIX[1][1] * VIEWPORT_SIZE.y);
		// Up close (within ≈ 15 m) a quarter of its size: a chase camera sees a bright nozzle, not a white blob.
		float w = wid * mix(0.25, 1.0, smoothstep(15.0, 150.0, d));
		float size = max(w, max(min_px, px_floor) * px);
		// Held at px_floor (Modern IAF's motors, bursts, re-entries): full brightness, a core that fills the point.
		v_far = px_floor > 0.0 ? 1.0 - clamp(w / size, 0.0, 1.0) : 0.0;
		v_gain = flick * (px_floor > 0.0 ? 1.0 : clamp(w / size, 0.35, 1.0));
		p = c + (INV_VIEW_MATRIX[0].xyz * (UV.x - 0.5) + INV_VIEW_MATRIX[1].xyz * (0.5 - UV.y)) * size;
	} else {
		vec3 side = cross(a, to_cam);
		side = length(side) > 1e-4 ? normalize(side) : INV_VIEW_MATRIX[0].xyz;
		v_gain = flick;
		v_far = 0.0;
		p = c + a * (UV.y * 1.15 - 0.15) * len * flick + side * (UV.x - 0.5) * wid;
	}
	POSITION = PROJECTION_MATRIX * (VIEW_MATRIX * vec4(p, 1.0));
}
void fragment() {
	vec3 col;
	if (halo) {
		float r2 = dot(v_uv - 0.5, v_uv - 0.5) * 4.0;
		float g = exp(-r2 * mix(70.0, 16.0, v_far)) * 5.0 + exp(-r2 * mix(14.0, 5.0, v_far)) * 1.1
			+ exp(-r2 * 4.0) * 0.25;
		col = mix(vec3(1.0, 0.62, 0.3), vec3(1.0, 0.9, 0.75), exp(-r2 * mix(30.0, 10.0, v_far))) * g * v_gain
			* (0.6 + 0.6 * v_end_on);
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
	ALBEDO = col * gain * tint * clouds_through(SCREEN_UV, VIEWPORT_SIZE, v_dist);
	ALPHA = 1.0;
}
"""

## Trails: {mi, mesh, pts: PackedVector3Array (one per point), born: PackedFloat64Array, along, verts, custom, uvs;
## the puffs' pverts, pcustom, puvs, puv2 (6 vertices per point)}.
var _trails: Array = []
## Each trail by its IafSmoke id.
var _by_id := {}
## owner key -> {trail, frame}
var _owners := {}
## The ribbons' points (IafSmoke) and the heads given this frame, laid at its end (`_flush`): the trails' ids, the
## heads, the clock then; the flames to place on them [[flame, trail]].
var _smoke = ClassDB.instantiate("IafSmoke")
var _q_ids := PackedInt64Array()
var _q_pos := PackedVector3Array()
var _q_now := PackedFloat64Array()
var _q_flames: Array = []
## Flames free to take: the first of `_flames` among them is taken (the lit ones are first).
var _spare := {}
## The CPU time of laying and uploading the points (µs; the air-defence bench reads it, campaign-plan.md §16.6).
var cost_us := 0
var _frame := 0
var _now := 0.0
var _smoke_mat: ShaderMaterial
var _flashes_on := 0  # bursts lighting the smoke last frame (flash_light)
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
	_smoke_mat = ShaderMaterial.new()
	_smoke_mat.shader = ShaderWarmup.shader(SMOKE_SHADER)
	_gpu_fx = load("res://shared/mission/gpu_fx.gd")
	_smoke_mat.set_shader_parameter("noise", _gpu_fx.noise_texture())
	_smoke_mat.set_shader_parameter("life", LIFE)
	_modern = not Settings.original_art()
	_smoke_mat.set_shader_parameter("modern", _modern)
	_flare_mat = _smoke_mat.duplicate()
	_flare_mat.set_shader_parameter("life", FLARE_LIFE)
	_flare_mat.set_shader_parameter("wscale", FLARE_WIDTH)
	_flame_mat = ShaderMaterial.new()
	_flame_mat.shader = ShaderWarmup.shader(FLAME_SHADER)
	_flame_mat.render_priority = 1  # after the smoke: it glows through it
	_glow_mat = _flame_mat.duplicate()
	_glow_mat.set_shader_parameter("halo", true)
	for i in MODERN_FLAMES if _modern else MAX_FLAMES:
		_flames.append(_make_flame(i < MAX_LIGHTS))
	for f in _flames:
		_spare[f] = true
	_sun = get_viewport().find_child("Sun", true, false) as DirectionalLight3D
	_set_layout()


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
		_instance_defaults(mi)
		root.add_child(mi)
		f[k] = mi
	f.flame.scale = Vector3(FLAME_W, 1.0, FLAME_LEN)
	f.glow.scale = Vector3(GLOW_D, GLOW_D, 1.0)
	if lit:
		var l := OmniLight3D.new()
		l.layers = preload("res://shared/terrain/night_lights.gd").LAYER
		l.light_color = Color(1.0, 0.62, 0.3)
		l.light_energy = LIGHT_ENERGY
		l.omni_range = 25.0
		l.shadow_enabled = false
		l.light_specular = 0.3
		l.add_to_group("scenery_lit")  # lights the buildings per pixel (scenery.gd LIT_GROUP)
		root.add_child(l)
		f.light = l
	return f


## The scene frame's origin moved by `s` (terrain_view.gd `_move_origin`): the meshes and flames less `s`; a ribbon's
## points stay in its mesh's frame (IafSmoke), so its new points take its `off`, the moves since it was made.
func move_origin(s: Vector3) -> void:
	for c in get_children():
		if c is Node3D and not c.top_level:
			c.position -= s
	for tr in _trails:
		tr.off += s


## The trail head of `key` (a missile, a rocket) is at `pos` this frame: its motor burns. `flare`: a burning flare's
## smoke (Modern IAF; no flame: decoy_fx.gd draws the flare). `diameter`: the missile's (m), Modern IAF's flame
## sized by it (IafFx.flame); 0 the default flame. Laid with the frame's other heads at its end (`_flush`).
func point(key, pos: Vector3, flare := false, diameter := 0.0) -> void:
	var o: Dictionary = _owners.get(key, {})
	var tr = o.get("trail")
	if tr == null or _frame - int(o.frame) > GAP_FRAMES or not _by_id.has(tr.id):
		tr = _new_trail(flare)
	if _q_ids.is_empty():
		_flush.call_deferred()
	_q_ids.append(tr.id)
	_q_pos.append(pos + tr.off)
	_q_now.append(_now)
	var f = o.get("flame")
	if f == null and not flare and not _spare.is_empty():
		for g in _flames:
			if _spare.has(g):
				f = g
				_spare.erase(g)
				break
	# Modern IAF: the flame's size by the diameter (IafFx.flame), once per owner.
	var fl = o.get("size")
	if fl == null and _modern and diameter > 0.0:
		fl = IafFx.flame(diameter)
	if f != null:
		_q_flames.append([f, tr, fl])
	_owners[key] = {"trail": tr, "frame": _frame, "flame": f, "size": fl}


## The heads given since the last call laid (IafSmoke.lay), each ribbon touched uploaded once, the flames placed: drawn
## this frame, whichever node gave its head.
func _flush() -> void:
	if _q_ids.is_empty():
		return
	var t0 := Time.get_ticks_usec()
	var rows: Array = _smoke.lay(_q_ids, _q_pos, _q_now, _modern)
	_q_ids.clear()
	_q_pos.clear()
	_q_now.clear()
	for r in rows:
		var tr = _by_id.get(r[0])
		if tr == null:
			continue
		tr.n = r[1]
		tr.last = r[2]
		tr.head = r[3] - tr.off
		tr.tan = r[4]
		# 2: updated in place by IafSmoke.lay itself.
		if int(r[5]) == 1:
			_rebuild(tr, r)
	for q in _q_flames:
		_place_flame(q[0], q[1], q[2])
	_q_flames.clear()
	cost_us += Time.get_ticks_usec() - t0


## Modern IAF: a burning flare's light, the motor glow's halo FLARE_GLOW m across (at least its `min_px` wide), for
## decoy_fx.gd to place on the flare and free when it burns out.
func flare_head() -> MeshInstance3D:
	return glow(FLARE_GLOW)


## A round glow `d` m across, at least `px` pixels (0: the motor glow's `min_px`), its brightness the instance
## parameter `gain`: a flare's light, an intercept's flash, a re-entering warhead's head, a jet's nozzle.
func glow(d: float, px := 0.0) -> MeshInstance3D:
	var q := QuadMesh.new()
	q.material = _glow_mat
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 50.0
	mi.scale = Vector3(d, d, 1.0)
	_instance_defaults(mi)
	mi.set_instance_shader_parameter("px_floor", px)
	return mi


## A streak `length` m along the node's +Z from its origin, `width` m wide: the motor flame's plume, used for a
## re-entering warhead's bright tail.
func streak(length: float, width: float) -> MeshInstance3D:
	var q := QuadMesh.new()
	q.material = _flame_mat
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = maxf(50.0, length)
	mi.scale = Vector3(width, 1.0, length)
	_instance_defaults(mi)
	return mi


## The flame shader's per-node parameters set to their defaults: one never set reads 0 (a black flame).
static func _instance_defaults(mi: GeometryInstance3D) -> void:
	mi.set_instance_shader_parameter("gain", 1.0)
	mi.set_instance_shader_parameter("px_floor", 0.0)
	mi.set_instance_shader_parameter("tint", Color.WHITE)


## Whether the motor of weapon `name` still burns at `age` s after launch; `motion_left` = its motion's time left.
static func burning(name: String, age: float, motion_left: float) -> bool:
	return age < float(MOTOR_BURN[name]) if MOTOR_BURN.has(name) else motion_left > 0.0


func _new_trail(flare := false) -> Dictionary:
	var same := _trails.filter(func(t): return t.flare == flare)
	if same.size() >= (FLARE_TRAILS if flare else MODERN_TRAILS if _modern else MAX_TRAILS):
		_drop(same[0])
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
		"id": _smoke.create(mesh),
		"n": 0,  # its points
		"last": _now,  # the newest point's birth
		"head": Vector3.ZERO,
		"tan": Vector3.FORWARD,  # the newest point's direction toward the head
		"t0": _now,
		"off": Vector3.ZERO,  # the origin's moves since it was made (move_origin)
	}
	_trails.append(tr)
	_by_id[tr.id] = tr
	return tr


func _drop(tr: Dictionary) -> void:
	_trails.erase(tr)
	_by_id.erase(tr.id)
	_smoke.remove(tr.id)
	tr.mi.queue_free()


## Live counts, for tests: ribbons, their points, lit flames.
func counts() -> Dictionary:
	_flush()
	var n := 0
	for tr in _trails:
		n += tr.n
	var f := 0
	for fl in _flames:
		f += 1 if fl.root.visible else 0
	return {"ribbons": _trails.size(), "points": n, "flames": f}


func _process(delta: float) -> void:
	_flush()
	_now += delta
	_frame += 1
	_set_smoke("now", _now)
	# Modern IAF only: 0 keeps the 1998 game's own pixel size from the projection.
	var pm := px_per_m(get_viewport()) if _modern else 0.0
	_set_smoke("px_m", pm)
	_flame_mat.set_shader_parameter("px_m", pm)
	_glow_mat.set_shader_parameter("px_m", pm)
	_set_smoke("wind", _gpu_fx.wind)
	if _sun != null and is_instance_valid(_sun):
		_set_smoke("sun_dir", _sun.global_basis.z)
		# The sun's colour at full strength while it is up: the time of day dims the light colour toward dusk (the
		# original's pre-lighting of the ground), but sunlit smoke facing a low sun still glows warm.
		var c: Color = _sun.light_color * minf(_sun.light_energy, 1.5)
		var peak := maxf(maxf(c.r, c.g), maxf(c.b, 1e-3))
		var up := clampf(_sun.global_basis.z.y * 10.0 + 0.5, 0.0, 1.0)
		# The daylight's share: the light's strength (at night the node is the moon's dim light), at least NIGHT_FLOOR
		# (inferred: moon- and starlit smoke).
		_set_smoke("day", clampf(peak, NIGHT_FLOOR, 1.0))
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
		if tr.n == 0 or _now - float(tr.last) > tr.life:
			_drop(tr)
	# Burnt out or gone (no point last frame): the flame goes out; the owner is forgotten after GAP_FRAMES.
	for k in _owners.keys():
		var o: Dictionary = _owners[k]
		var gap := _frame - int(o.frame)
		if gap > 1 and o.flame != null:
			o.flame.root.visible = false
			_spare[o.flame] = true
			o.flame = null
		if gap > GAP_FRAMES or not _by_id.has(o.trail.id):
			if o.flame != null:
				o.flame.root.visible = false
				_spare[o.flame] = true
			_owners.erase(k)


## Metres per pixel at 1 m from the viewport's camera (2 tan(fov / 2) / its height; the camera keeps its height): the
## effects' least sizes in pixels; 0 without a camera.
static func px_per_m(vp: Viewport) -> float:
	var cam := vp.get_camera_3d() if vp != null else null
	var h := vp.get_visible_rect().size.y if vp != null else 0.0
	if cam == null or h <= 0.0 or cam.projection != Camera3D.PROJECTION_PERSPECTIVE:
		return 0.0
	return 2.0 * tan(deg_to_rad(cam.fov) / 2.0) / h


## Modern IAF: the intercepts' light pulses on the smoke (damage_effects.gd `_update_bursts`): `lit` = [[world
## position, light energy, reach m], …]; the four strongest are drawn (the smoke shader's `flashes`).
func flash_light(lit: Array) -> void:
	if not _modern or (lit.is_empty() and _flashes_on == 0):
		return
	lit.sort_custom(func(a, b): return a[1] > b[1])
	var f := PackedVector4Array()
	var r := Vector4.ONE
	for i in 4:
		f.append(Vector4(lit[i][0].x, lit[i][0].y, lit[i][0].z, lit[i][1]) if i < lit.size() else Vector4.ZERO)
		if i < lit.size():
			r[i] = lit[i][2]
	_flashes_on = lit.size()
	_set_smoke("flashes", f)
	_set_smoke("flash_reach", r)


func _set_smoke(param: String, value) -> void:
	_smoke_mat.set_shader_parameter(param, value)
	_flare_mat.set_shader_parameter(param, value)


## `size`: Modern IAF's flame for the missile's diameter (IafFx.flame: plume length, width, glow), null the default.
func _place_flame(f: Dictionary, tr: Dictionary, size = null) -> void:
	if tr.n < 2:
		return
	if _modern:
		var fl: Vector3 = size if size != null else Vector3(FLAME_LEN, FLAME_W, GLOW_D)
		f.flame.scale = Vector3(fl.y, 1.0, fl.x)
		f.glow.scale = Vector3(fl.z, fl.z, 1.0)
		f.glow.set_instance_shader_parameter("px_floor", FLAME_PX if size != null else 0.0)
	var back: Vector3 = -tr.tan
	var nozzle: Vector3 = tr.head - back * NOZZLE
	f.root.visible = true
	if f.has("light") and _modern:
		f.light.light_energy = LIGHT_ENERGY * smoothstep(0.0, LIGHT_RAMP, _now - float(tr.t0))
	# In this node's frame, the scene's (the points').
	f.root.transform = Transform3D(
		Basis.looking_at(-back, Vector3.UP if absf(back.y) < 0.99 else Vector3.RIGHT), nozzle
	)


## The ribbon's whole mesh from IafSmoke.lay's row `r`: the strip and the puffs, with room to grow into; its bounds
## the points' (the room's parked vertices draw nothing).
func _rebuild(tr: Dictionary, r: Array) -> void:
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = r[6]
	arr[Mesh.ARRAY_TEX_UV] = r[7]
	arr[Mesh.ARRAY_CUSTOM0] = r[8]
	tr.mesh.clear_surfaces()
	tr.mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLE_STRIP, arr, [], {}, SMOKE_FORMAT)
	var puffs := []
	puffs.resize(Mesh.ARRAY_MAX)
	puffs[Mesh.ARRAY_VERTEX] = r[9]
	puffs[Mesh.ARRAY_TEX_UV] = r[10]
	puffs[Mesh.ARRAY_TEX_UV2] = r[11]
	puffs[Mesh.ARRAY_CUSTOM0] = r[12]
	tr.mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, puffs, [], {}, SMOKE_FORMAT)
	tr.mesh.surface_set_material(0, tr.mat)
	tr.mesh.surface_set_material(1, tr.mat)
	tr.mesh.custom_aabb = r[13]


## Draws the smoke and flame materials once, too small to see, under `parent` (damage_effects.gd `warm_up`'s node in
## front of the camera, freed with the loading screen): the first missile in flight compiles no shader.
func warm_up(parent: Node3D) -> void:
	var n := Node3D.new()
	n.name = "MissileFxWarmUp"
	var m := _tiny()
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


## A ribbon's two surfaces (the strip, the puffs) with one tiny triangle each.
static func _tiny() -> ArrayMesh:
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
	return m


## Where the ribbons' vertex fields sit in the mesh's streams, for IafSmoke to write them in place: per surface [vertex
## stride, position, attribute stride, UV, (the puffs') UV2, CUSTOM0], bytes.
func _set_layout() -> void:
	var m := _tiny()
	var rs := RenderingServer
	var out := []
	for i in 2:
		var f := m.surface_get_format(i)
		var n := m.surface_get_array_len(i)
		var a := PackedInt64Array(
			[
				rs.mesh_surface_get_format_vertex_stride(f, n),
				rs.mesh_surface_get_format_offset(f, n, Mesh.ARRAY_VERTEX),
				rs.mesh_surface_get_format_attribute_stride(f, n),
				rs.mesh_surface_get_format_offset(f, n, Mesh.ARRAY_TEX_UV),
			]
		)
		if i == 1:
			a.append(rs.mesh_surface_get_format_offset(f, n, Mesh.ARRAY_TEX_UV2))
		a.append(rs.mesh_surface_get_format_offset(f, n, Mesh.ARRAY_CUSTOM0))
		out.append(a)
	_smoke.set_layout(out[0], out[1])
