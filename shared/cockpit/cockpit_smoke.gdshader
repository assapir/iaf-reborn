shader_type canvas_item;
// Smoke in the cockpit (iaf-flight ecs.rs): a drifting haze over the whole view, thinner in streaks until it is thick.
uniform float smoke = 0.0;
uniform vec3 tint : source_color = vec3(0.63);
// In whole numbers: a sine's rounding differs between a cell and its neighbour on some GPUs, and the cells' edges show.
float hash(ivec2 p) {
	uint h = uint(p.x) * 374761393u + uint(p.y) * 668265263u;
	h = (h ^ (h >> 13u)) * 1274126177u;
	return float((h ^ (h >> 16u)) & 65535u) / 65535.0;
}
float noise(vec2 p) {
	ivec2 i = ivec2(floor(p));
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + ivec2(1, 0)), f.x), mix(hash(i + ivec2(0, 1)), hash(i + ivec2(1, 1)), f.x), f.y);
}
void fragment() {
	vec2 p = UV * vec2(3.2, 1.8);
	float n = 0.65 * noise(p + vec2(0.05, 0.12) * TIME) + 0.35 * noise(p * 2.3 - vec2(0.09, -0.16) * TIME);
	COLOR = vec4(tint * (0.9 + 0.2 * n), clamp(smoke * (0.55 + 0.6 * n), 0.0, 0.93));
}
