// The canopy bow's mirrors (cockpit3d_mirrors.gd, docs/f15i.md §4.1). The glass is a convex metal, so its reflection of
// the sky is the scene's own (the sky's radiance, with the horizon as the jet flies). Over it, along each reflected ray:
//   - below the horizon the ground: the theatre's photo where the ray meets level ground `height` m below, lit by
//     `light`, under the flight's haze (its share grows with the distance; `aerial` of it is the sky's own colour);
//   - the jet itself aft of the mirrors (the seat, the canopy, the fins): the picture `jet`, taken by a camera at the
//     middle mirror every few seconds; `to_jet` turns a point of the mirror's mesh into that picture's clip space.
shader_type spatial;
// The sun is in the sky's radiance. Godot's specular occlusion dims a metal's reflection by the ambient light: at night
// it left a fifteenth of the sky.
render_mode cull_back, specular_disabled, specular_occlusion_disabled;

uniform sampler2D jet : filter_linear, repeat_disable, hint_default_transparent;
uniform mat4 to_jet;
uniform sampler2D ground : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec4 ground_rect;  // x, z of its north-west corner from the jet, 1 / its width, 1 / its height; z 0: none
uniform vec2 ground_valid = vec2(1.0);  // the part of it that is the theatre's (black past it)
uniform vec3 ground_mean : source_color = vec3(0.5, 0.45, 0.38);  // where the photo does not reach
uniform float height = 1000.0;
uniform vec3 light = vec3(1.0);
uniform vec3 haze = vec3(0.6);
uniform vec3 sun_haze = vec3(0.0);  // the sun's scatter in the haze, and the way to the sun
uniform vec3 sun_dir = vec3(0.0, 1.0, 0.0);
uniform float haze_density = 0.00003;
uniform float aerial = 0.3;
uniform float view_far = 200000.0;  // the flight camera's
global uniform float terrain_grade;

// The glass's reflectance (inferred: an aluminised mirror behind glass, a little grey).
const vec3 TINT = vec3(0.80, 0.82, 0.82);
// The jet's picture is taken from one point, the three mirrors hang 0.4 m apart: a ray meets it this far out (mesh
// units, half size: 1.5 m), where the seats and the canopy's hoop are.
const float NEAR = 0.75;

varying vec3 at;
varying vec3 out_n;
varying vec3 eye;

void vertex() {
	at = VERTEX;
	out_n = NORMAL;
	eye = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
}

void fragment() {
	vec3 ray = reflect(normalize(at - eye), normalize(out_n));
	vec3 dir = normalize(mat3(MODEL_MATRIX) * ray);
	vec3 seen = vec3(0.0);
	float sky = 1.0;
	float blur = 0.0;
	// The horizon's edge one pixel soft.
	float below = smoothstep(0.0, 1.0, -dir.y / max(fwidth(dir.y), 1e-5) + 0.5);
	float far = height / max(-dir.y, 1e-4);
	vec2 uv = (dir.xz * far - ground_rect.xy) * ground_rect.zw;
	vec2 dx = dFdx(uv);
	vec2 dy = dFdy(uv);
	if (below > 0.0) {
		float clear = exp(-haze_density * far);
		// The photo fades into the mean colour before its edge.
		vec2 inside = min(uv, ground_valid - uv);
		float has = ground_rect.z > 0.0 ? smoothstep(0.0, 0.08, min(inside.x, inside.y)) : 0.0;
		vec3 c = mix(ground_mean, textureGrad(ground, uv, dx, dy).rgb, has);
		c /= 1.0 + terrain_grade * dot(c, vec3(0.2126, 0.7152, 0.0722));  // terrain.gdshader's grade
		vec3 air = haze * (1.0 - aerial) + sun_haze * pow(max(dot(dir, sun_dir), 0.0), 8.0);  // Godot's fog
		seen = mix(air, c * light, clear) * below;
		sky = mix(1.0, (1.0 - clear) * aerial, below);
		// Godot's fog takes the sky blurred, less with the distance (its mip 1 - far / view_far); a metal's roughness
		// takes the mip as its square root.
		float mip = clamp(1.0 - far / view_far, 0.0, 1.0);
		blur = mip * mip * below;
	}
	vec4 p = to_jet * vec4(at + ray * NEAR, 1.0);
	vec2 q = p.xy / p.w * vec2(0.5, -0.5) + 0.5;
	if (p.w > 0.0 && q == clamp(q, 0.0, 1.0)) {
		vec4 j = texture(jet, q);  // premultiplied
		seen = seen * (1.0 - j.a) + j.rgb;
		sky *= 1.0 - j.a;
	}
	METALLIC = 1.0;
	ROUGHNESS = blur;
	// Godot bends a rough metal's reflection toward its normal by roughness²: the normal that brings it back on the ray.
	vec3 to = normalize(mat3(VIEW_MATRIX) * dir);
	float turn = max(acos(clamp(dot(VIEW, to), -1.0, 1.0)), 1e-3);  // 0 has no direction to normalize
	float part = turn / (2.0 - blur * blur);
	NORMAL = normalize(sin(turn - part) * VIEW + sin(part) * to);
	// A dark or rough metal loses more of the sky than its colour says, a white one nothing: the metal is white and FOG,
	// which Godot mixes over the shaded pixel, thins the sky to its share and adds the rest.
	ALBEDO = TINT / TINT.g;
	float share = TINT.g * sky;
	FOG = vec4(TINT * seen / max(1.0 - share, 1e-3), 1.0 - share);
}
