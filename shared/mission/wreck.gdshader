// Modern IAF's burnt-out wrecks (mission/wrecks.gd; modern-iaf/docs/weapons.md §2.1): one material for all. COLOR is
// the model's paint (rgb, linear) and how burnt the place is (a); the soot, the bare metal's brown oxide and the ash
// come from noise in the wreck's own frame.
shader_type spatial;
render_mode cull_disabled;

#include "res://shared/terrain/heat.gdshaderinc"

uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
instance uniform float heat = 0.0;  // what an infrared camera sees: 1 at the hit, cooling
instance uniform float glow = 0.0;  // the embers
instance uniform float masonry = 0.0;  // 1: a ruined building's concrete and sheet (crates/iaf-avionics/src/ruin.rs)

// Metal and earth cooled to the air's day (inferred).
const vec2 COLD = vec2(0.4, 0.62);

varying vec3 v_pos;
varying vec3 v_normal;

void vertex() {
	v_pos = VERTEX;
	v_normal = NORMAL;
	if (PROJECTION_MATRIX[3][3] == 0.0) {
		// A little nearer the eye along its line of sight than the craters' patches (crater.gdshader), so none covers it.
		// Not in the sun's shadow pass (orthogonal).
		vec4 v = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
		POSITION = PROJECTION_MATRIX * vec4(v.xyz * 0.998, 1.0);
	} else {
		POSITION = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	}
}

vec2 around(vec3 p, vec3 w) {
	return texture(noise, p.zy).rg * w.x + texture(noise, p.xz).rg * w.y + texture(noise, p.xy).rg * w.z;
}

void fragment() {
	vec3 w = abs(v_normal);
	w = w / max(w.x + w.y + w.z, 1e-3);
	// Three sizes that share no multiple, so the tile does not show on a building.
	vec2 wide = around(v_pos * 0.031 + 0.1, w);
	vec2 broad = mix(around(v_pos * 0.117, w), wide, 0.5);
	vec2 fine = around(v_pos * 0.53 + 0.3, w);
	if (ir_camera(CAMERA_VISIBLE_LAYERS)) {
		float h = clamp(heat * (0.75 + 0.5 * broad.r), 0.0, 1.0);
		vec3 lit = vec3(0.0);
		ir_surface(mix(COLD - 0.12 * fine.r, vec2(1.0), h), lit, SPECULAR, EMISSION);
		ALBEDO = lit;
	} else {
		// Soot and oxide run into each other; ash lies on what looks up.
		vec3 soot = vec3(0.03, 0.028, 0.026);
		vec3 oxide = vec3(0.105, 0.062, 0.038);
		vec3 ash = vec3(0.17, 0.162, 0.15);
		vec3 burnt = mix(soot, oxide, smoothstep(0.3, 0.75, broad.r + 0.25 * (fine.r - 0.5)));
		burnt = mix(burnt, ash, smoothstep(0.35, 0.8, broad.g + 0.3 * (fine.g - 0.5)) * (0.12 + 0.5 * max(v_normal.y, 0.0)));
		burnt *= 0.75 + 0.5 * fine.r;
		float bare = smoothstep(-0.3, 0.3, COLOR.a - 0.35 - 0.5 * (broad.r * 0.8 + fine.r * 0.2));
		vec3 c = mix(COLOR.rgb * (0.65 + 0.3 * fine.r) * mix(1.0, 0.4, COLOR.a), burnt, bare);
		if (masonry > 0.5) {
			// Stained concrete under dust, black where it burnt.
			float black = smoothstep(0.2, 1.0, COLOR.a + 1.0 * (wide.r - 0.5) + 0.5 * (broad.r - 0.5) + 0.4 * (fine.r - 0.5));
			float grit = around(v_pos * 2.3, w).r;
			c = COLOR.rgb * (0.45 + 0.6 * fine.r + 0.5 * grit);
			c = mix(c, vec3(0.3, 0.255, 0.2) * (0.45 + 0.6 * fine.r + 0.5 * grit), 0.35 * max(v_normal.y, 0.0));
			c = mix(c, soot * (0.8 + 1.4 * grit), 0.9 * black);
			bare = black;
		}
		ALBEDO = FRONT_FACING ? c : c * 0.45;
		ROUGHNESS = 0.92;
		SPECULAR = 0.25;
		float ember = smoothstep(0.66, 0.85, fine.r * 0.7 + broad.g * 0.35) * bare;
		EMISSION = vec3(1.0, 0.24, 0.03) * ember * glow * 0.7;
	}
}
