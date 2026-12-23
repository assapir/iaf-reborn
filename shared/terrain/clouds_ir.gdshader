// Clouds Volumetric in the infrared pictures (volumetric_clouds.gd; docs/rendering.md §8.4): the same clouds as
// clouds_march.glsl's cumulus, as heat only. A full-screen quad each infrared camera draws in one pass at its own
// pixels: no light, no jitter and no history, so it is steady and has no dots. Every other camera drops it in vertex().
shader_type spatial;
render_mode unshaded, fog_disabled, depth_test_disabled, depth_draw_never, blend_mix, cull_disabled, shadows_disabled;

#include "res://shared/terrain/heat.gdshaderinc"

uniform sampler3D shape_tex : filter_linear, repeat_enable;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
// clouds_march.glsl's `layer` (base, top (m), coverage, extinction (1/m)) and its wind offset x, z (m).
uniform vec4 layer = vec4(1200.0, 2500.0, 0.3, 0.12);
uniform vec2 offset = vec2(0.0);
// Where the infrared's haze begins and is whole (m; terrain_view.gd _sensor_look): the clouds fade out over it.
uniform vec2 haze = vec2(10000.0, 90000.0);

const int STEPS = 96;
// A step's share of its distance (by the picture's half height as a tangent: finer when zoomed in; its limits), and its
// least length (m). A ray that needs more than STEPS of them takes longer ones.
const float GROW = 0.06;
const vec2 GROW_LIMITS = vec2(0.01, 0.03);
const float MIN_STEP = 60.0;
// What the detail noise takes off the edges: its mean is 0.25, and less keeps the size of the clouds with their ragged
// edges in the main view.
const float ERODE = 0.18;
// Past this optical depth nothing shows through (2 %).
const float OPAQUE = 4.0;

// clouds_march.glsl density() for the cumulus, its edges eroded by the detail noise's mean (its lod 2).
float density(vec3 pos) {
	float hf = (pos.y - layer.x) / (layer.y - layer.x);
	vec3 q = pos + vec3(offset.x, 0.0, offset.y);
	float cov = clamp(layer.z + (textureLod(shape_tex, vec3(q.x / 60000.0, 0.37, q.z / 60000.0), 0.0).g - 0.5) * 1.2, 0.0, 1.0);
	if (cov <= ERODE) {
		return 0.0;  // a gap between the fields of clouds
	}
	vec4 n = textureLod(shape_tex, q / 9000.0, 0.0);
	float low = n.g * 0.625 + n.b * 0.25 + n.a * 0.125 - 1.0;
	float s = (n.r - low) / (1.0 - low) * smoothstep(0.0, 0.08, hf) * smoothstep(1.0, 0.35, hf);
	s = clamp((s - 1.0 + cov) / cov, 0.0, 1.0) * cov;
	return max((s - ERODE) / (1.0 - ERODE), 0.0);
}

void vertex() {
	// A full-screen quad at the far plane (reverse Z), or nothing.
	POSITION = ir_camera(CAMERA_VISIBLE_LAYERS) ? vec4(VERTEX.xy * 2.0, 0.0, 1.0) : vec4(2.0, 2.0, 0.0, 1.0);
}

void fragment() {
	float depth = textureLod(depth_tex, SCREEN_UV, 0.0).r;
	vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, max(depth, 1e-7), 1.0);
	float scene = depth <= 0.0 ? haze.y : length(v.xyz / v.w);
	vec3 o = INV_VIEW_MATRIX[3].xyz;
	vec3 d = mat3(INV_VIEW_MATRIX) * normalize(v.xyz / v.w);
	float dy = abs(d.y) < 1e-5 ? 1e-5 : d.y;
	vec2 planes = (layer.xy - o.y) / dy;
	float t = max(min(planes.x, planes.y), 0.0);
	float end = min(max(planes.x, planes.y), min(scene, haze.y));
	if (t >= end) {
		discard;
	}
	float grow = clamp(GROW * abs(INV_PROJECTION_MATRIX[1][1]), GROW_LIMITS.x, GROW_LIMITS.y);
	float bend = clamp(MIN_STEP / grow, t, end);  // where the steps start to grow
	float stretch = max(((bend - t) / MIN_STEP + log(end / max(bend, 1.0)) / grow) / float(STEPS - 1), 1.0);
	float od = 0.0;
	float seen = 0.0;  // the clouds' share of the picture, each by the haze before it
	float last = density(o + d * t);
	for (int i = 0; i < STEPS && t < end && od < OPAQUE; i++) {
		float next = min(t + max(MIN_STEP, t * grow) * stretch, end);
		float den = density(o + d * next);
		float more = od + 0.5 * (last + den) * (next - t) * layer.w;
		seen += (exp(-od) - exp(-more)) * (1.0 - smoothstep(haze.x, haze.y, next));
		od = more;
		last = den;
		t = next;
	}
	ALBEDO = vec3(IR_CLOUD, 0.0);
	ALPHA = seen;
}
