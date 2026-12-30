// Modern IAF's craters and scorched earth (mission/wrecks.gd; modern-iaf/docs/weapons.md §2.1): patches laid on the
// ground. The bowl is drawn in depth inside a flat patch: each pixel's view is followed down to the bowl's wall. UV is
// the place in the mark (m, X east, Y south), CUSTOM0 = (rim radius, depth, reach, ground: 0 soil, 1 runway, 2 roof),
// CUSTOM1 = (seed, birth on the mission's clock).
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, shadows_disabled;

#include "res://shared/terrain/heat.gdshaderinc"
#include "res://shared/terrain/clouds_behind.gdshaderinc"

uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
uniform float now = 0.0;
// Warm for some minutes after the burst (inferred).
const float COOL_S = 300.0;

varying flat vec4 v_shape;
varying flat vec2 v_age;
varying vec3 v_ray;

void vertex() {
	v_shape = CUSTOM0;
	v_age = CUSTOM1.xy;
	v_ray = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz - CAMERA_POSITION_WORLD;
	// Nearer the eye along its own line of sight, more the further it is: over the coarser ground drawn far away.
	vec3 v = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float d = length(v);
	VERTEX = v;
	v *= 1.0 - min(0.05 + 0.0015 * d, 0.5 * d) / d;
	NORMAL = MODELVIEW_NORMAL_MATRIX * NORMAL;
	POSITION = PROJECTION_MATRIX * vec4(v, 1.0);
}

void fragment() {
	float rim = v_shape.x;
	float seed = v_age.x;
	vec2 q = UV;
	float r = length(q);
	vec2 dir = q / max(r, 1e-3);
	// The edge is uneven, the throw goes out in rays.
	float lobes = texture(noise, dir * 0.13 + seed).r - 0.5;
	float rays = texture(noise, dir * 0.55 + seed * 3.0).g;
	// Three sizes that share no multiple: clods without a pattern.
	float grain = texture(noise, q * 0.023 + seed).r * 0.4 + texture(noise, q * 0.071 + seed).g * 0.35
		+ texture(noise, q * 0.19 + seed).r * 0.25;
	float fine = texture(noise, q * 0.113 + seed).r * 0.4 + texture(noise, q * 0.31 + seed).g * 0.35
		+ texture(noise, q * 0.83 + seed).r * 0.25;
	float reach = v_shape.z;
	float far = r / reach;
	vec3 soot = vec3(0.03, 0.026, 0.022);
	vec3 n = vec3(0.0, 1.0, 0.0);
	vec3 col;
	float a;
	float warm = exp(-max(now - v_age.y, 0.0) / COOL_S);
	float hot = warm * (1.0 - smoothstep(0.1, 0.9, far));
	if (rim > 0.0) {
		float x = r / (rim * (1.0 + 0.45 * lobes));
		bool runway = v_shape.w > 0.5;
		vec3 dug = vec3(0.2, 0.145, 0.095) * (0.6 + 0.8 * fine);
		vec3 thrown = mix(vec3(0.2, 0.145, 0.095), vec3(0.5, 0.41, 0.3), smoothstep(0.25, 0.8, fine));
		// Broken slabs stand round a runway's crater.
		vec3 slab = mix(dug, vec3(0.19, 0.187, 0.18), smoothstep(0.3, 0.6, fine));
		if (x < 1.0 && v_shape.y > 0.0) {
			float dep = v_shape.y / rim;
			vec2 p = dir * x;
			vec3 d = normalize(v_ray);
			float qa = dep * dot(d.xz, d.xz);
			float qb = 2.0 * dep * dot(p, d.xz) - d.y;
			float qc = dep * (1.0 - x * x);
			float t = 2.0 * qc / (qb + sqrt(max(qb * qb + 4.0 * qa * qc, 1e-6)));
			vec2 h = p + d.xz * t;
			float hr = min(length(h), 1.0);
			float lumps = texture(noise, h * 0.4 + seed).r;
			n = normalize(vec3(-2.0 * dep * h.x, 1.0, -2.0 * dep * h.y) + (lumps - 0.5) * vec3(1.1, 0.0, 0.9));
			col = mix(soot * 1.5, dug, smoothstep(0.15, 0.85, hr + 0.35 * (lumps - 0.5)));
			col *= 0.45 + 0.55 * hr;  // the sky seen from the bottom
			if (runway) {
				col = mix(col, slab * 0.6, smoothstep(0.86, 0.95, hr));
			}
			a = 1.0;
			hot = warm;
		} else {
			// Round the hole, and all of a filled one (depth 0: a wreck stands over it).
			float out_ = max(r - rim, 0.0) / max(reach - rim, 0.1);
			float lean = 0.5 * smoothstep(0.6, 1.0, x) * (1.0 - smoothstep(0.0, 0.25, out_));
			vec3 lip = runway ? slab : thrown;
			col = mix(lip, mix(soot * 2.5, thrown, 0.35 + 0.4 * grain), 0.7 * smoothstep(0.05, 0.4, out_));
			n = normalize(vec3(dir.x * lean, 1.0, dir.y * lean) + (fine - 0.5) * vec3(0.7, 0.0, 0.7));
			float strewn = (1.0 - smoothstep(0.1, 0.3 + 1.1 * rays * rays * 1.6, out_)) * smoothstep(0.1, 0.95, 0.75 * grain + 0.55 * (1.0 - out_) * fine);
			a = clamp(max(strewn, 1.0 - smoothstep(0.02, 0.2, out_)), 0.0, 1.0) * (1.0 - smoothstep(0.85, 1.0, far));
		}
	} else {
		col = soot * (0.8 + 1.2 * fine);
		a = (1.0 - smoothstep(0.35, 0.8 + 0.35 * (rays - 0.5), far + 0.5 * (grain - 0.5))) * (1.0 - smoothstep(0.85, 1.0, far));
		a *= 0.62 + 0.4 * fine;
	}
	if (ir_camera(CAMERA_VISIBLE_LAYERS)) {
		vec3 lit = vec3(0.0);
		// Turned earth: warmer than the open ground at night, cooler by day.
		ir_surface(mix(vec2(0.42, 0.45), vec2(0.95), hot), lit, SPECULAR, EMISSION);
		ALBEDO = lit;
		ALPHA = a * (0.4 + 0.6 * max(hot, float(rim > 0.0)));
	} else {
		ALBEDO = clouds_mix(SCREEN_UV, VIEWPORT_SIZE, length(VERTEX), col);
		ALPHA = a * clouds_through(SCREEN_UV, VIEWPORT_SIZE, length(VERTEX));
		ROUGHNESS = 1.0;
		SPECULAR = 0.05;
		NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	}
}
