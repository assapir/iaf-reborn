// Modern IAF's ground beyond its photo's detail (modern-iaf/docs/terrain.md §19), included by terrain.gdshader after
// height_at(). Three parts, each off in the original game (its project.godot's globals 0 / 100,000):
// - The relief (terrain_far_detail): the light falls on a normal made per pixel from the height texture (the four
//   height texels around the pixel, each by central differences, one-sided at the texture's edge, blended
//   bilinearly), where a far node's mesh of 32 × 32 quads (terrain.gd far_quads: 2 km quads in a 65.5 km node)
//   smooths the ridges away. A node with a vertex per height texel keeps its vertex normals: the same light.
// - The ground's own detail (terrain_far_detail), on the 32 m and coarser colour only: rock on the slopes (darker and
//   greyer) at every distance; where the colour's texel spans several pixels (texel_m over the pixel's footprint),
//   patches of ≈ 2.5 km and 600 m in tone, a 150 m grain and a normal detail of ≈ 40 m. The 2 m and 8 m photo
//   resolves its own ground: nothing there.
// - Snow (terrain_snow_line, m; 100,000 = none): above a snow line set by the flight's date (time_of_day.gd
//   snow_line), lower on north-facing slopes and higher on south-facing ones, patchy at its edge, thin on cliffs.
global uniform float terrain_far_detail;
global uniform float terrain_snow_line;

varying vec2 v_ht;  // the height texture position (texels), as vertex() reads it

// The height gradient (raw units per texel) at texel c: central differences, one-sided at the texture's edge (its
// first and last texels), so a far node's border strip keeps its full slope.
vec2 far_grad(ivec2 c, ivec2 last) {
	ivec2 a = max(c - 1, ivec2(0));
	ivec2 b = min(c + 1, last);
	return vec2((raw_at(ivec2(b.x, c.y)) - raw_at(ivec2(a.x, c.y))) / float(max(b.x - a.x, 1)),
			(raw_at(ivec2(c.x, b.y)) - raw_at(ivec2(c.x, a.y))) / float(max(b.y - a.y, 1)));
}

// Model-space normal at height-texture position t: the four surrounding texels' gradients, blended bilinearly
// (16 reads).
vec3 far_relief_normal(vec2 t) {
	vec2 f = floor(t);
	vec2 w = t - f;
	ivec2 p = ivec2(f);
	ivec2 last = textureSize(height_tex, 0) - 1;
	vec2 g = mix(mix(far_grad(p, last), far_grad(p + ivec2(1, 0), last), w.x),
			mix(far_grad(p + ivec2(0, 1), last), far_grad(p + ivec2(1, 1), last), w.x), w.y);
	g *= 2.0 / height_scale * units_to_metres;  // per two texels, as vertex() takes it
	return normalize(vec3(-g.x, 2.0 * h_texel_m, -g.y));
}

// The relief: `n` (view space) replaced by the per-pixel normal on a far node's coarse mesh, off the open sea (a
// node with a vertex per height texel keeps its vertex normals: the same light, without the 12 reads).
void far_relief(inout vec3 n, mat4 view, float sea_k) {
	if (terrain_far_detail > 0.0 && sea_k < 0.5 && h_span > quads + 0.5) {
		n = normalize((view * vec4(far_relief_normal(v_ht), 0.0)).xyz);
	}
}

// The ground's detail and the snow, on the ground's colour `c`, normal `n` (view space) and roughness. n_geo: the
// relief's normal (view space); xz: world position; dx / dy its screen derivatives; h_m: height (m); water: the
// sea's or the water's share (neither there); k_off: with the ground textures' share (no detail there).
void far_ground(inout vec3 c, inout vec3 n, inout float rough, vec3 n_geo, vec2 xz, vec2 dx, vec2 dy, float h_m,
		float water, float k_off, mat4 view, mat4 inv_view) {
	vec3 nw = (inv_view * vec4(n_geo, 0.0)).xyz;
	float slope = 1.0 - nw.y;
	float rock = 0.0;
	float m15 = 2.0;  // the 150 m noise once read (2: not read)
	if (terrain_far_detail > 0.0) {
		float fpx = max(max(length(dx), length(dy)), 1e-3);
		float texel_m = node_m / (float(textureSize(colour_tex, 0).x) * max(uv_scale, 1e-6));
		// Rock on the slopes over ≈ 20–35° of the 32 m and coarser colour, at every distance: darker and greyer, so the
		// ridges read in the photo's flat tone (the satellite's median colour is one pale beige on slope and plain).
		float k = smoothstep(2.0, 6.0, texel_m / fpx) * smoothstep(12.0, 30.0, texel_m) * (1.0 - k_off);
		if (texel_m > 12.0 && k_off < 1.0) {
			m15 = textureGrad(terrain_detail_tex, xz / 150.0, dx / 150.0, dy / 150.0).r - 0.5;
			rock = smoothstep(0.06, 0.18, slope + 0.08 * m15) * smoothstep(12.0, 30.0, texel_m) * (1.0 - k_off);
			float lr = dot(c, vec3(0.2126, 0.7152, 0.0722));
			c = mix(c, mix(vec3(lr), c, 0.55) * (0.72 + 0.6 * m15), rock * 0.6);
		}
		if (k > 0.0) {
			mat2 r1 = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8));
			mat2 r2 = mat2(vec2(0.28, -0.96), vec2(0.96, 0.28));
			float n1 = textureGrad(terrain_detail_tex, r1 * xz / 2500.0, r1 * dx / 2500.0, r1 * dy / 2500.0).r - 0.5;
			float n2 = textureGrad(terrain_detail_tex, r2 * xz / 600.0, r2 * dx / 600.0, r2 * dy / 600.0).r - 0.5;
			float lum = dot(c, vec3(0.2126, 0.7152, 0.0722));
			// Patches toward a deeper, more saturated colour (growth, damp soil) or a paler, drier one.
			float patch = clamp(1.6 * n1 + 1.2 * n2, -1.0, 1.0);
			vec3 deep = c * c / max(lum, 0.01);
			vec3 dry = mix(vec3(lum), c, 0.8) * 1.15;
			vec3 g = patch < 0.0 ? mix(c, deep, -0.5 * patch) : mix(c, dry, 0.35 * patch);
			g *= 1.0 + 0.5 * (m15 > 1.0 ? 0.0 : m15);
			c = mix(c, g, k);
			// Gullies and rubble: the detail normal at ≈ 40 m (tangent x along world X, y along Z).
			vec3 nd = textureGrad(terrain_detail_normal, xz / 40.0, dx / 40.0, dy / 40.0).rgb * 2.0 - 1.0;
			vec3 t = normalize((view * vec4(1.0, 0.0, 0.0, 0.0)).xyz);
			t = normalize(t - n * dot(n, t));
			vec3 b = cross(n, t);
			n = normalize(mix(n, normalize(t * nd.x + b * nd.y + n * max(nd.z, 0.1)), 0.35 * k * mix(0.5, 1.0, rock)));
		}
	}
	// Snow only within reach of the line (its lowest: 350 m on a north face, 250 + 125 m of patches, the edge's 60 m).
	if (h_m > terrain_snow_line - 800.0) {
		// North-facing (Godot −Z) slopes keep it lower, south-facing ones lose it higher; its edge patchy; cliffs over
		// ≈ 45° hold little.
		// The patches: the 150 m noise (one read, shared with the rock) and a smooth wave of ≈ 10–15 km (no read: a
		// texture read over the whole screen cost ≈ 0.8 ms on the Iris Xe at 2560 × 1440).
		if (m15 > 1.0) {
			m15 = textureGrad(terrain_detail_tex, xz / 150.0, dx / 150.0, dy / 150.0).r - 0.5;
		}
		float m1 = 0.5 * sin(xz.x / 2300.0 + 1.3 * sin(xz.y / 3700.0)) * sin(xz.y / 3100.0 + 0.7 * sin(xz.x / 4100.0));
		float line = terrain_snow_line + 350.0 * nw.z * min(slope * 4.0, 1.0) + 500.0 * m1 + 250.0 * m15;
		float s = smoothstep(line - 60.0, line + 120.0, h_m) * (1.0 - smoothstep(0.35, 0.6, slope)) * (1.0 - water);
		if (s > 0.0) {
			// Fresh snow (albedo ≈ 0.8), a little blue in the shade of its own texture.
			c = mix(c, vec3(0.78, 0.8, 0.84), s);
			rough = mix(rough, 0.6, s);
		}
	}
}
