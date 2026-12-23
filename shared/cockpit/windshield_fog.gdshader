shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
uniform float fog = 0.0;
uniform vec3 tint : source_color = vec3(0.75);
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
void fragment() {
	vec2 d = (UV - 0.5) * vec2(2.0, 2.0);
	// From the windshield's foot (the hot air's outlet clears it last) upward.
	float edge = 1.0 - smoothstep(0.55, 1.0, length(d));
	ALBEDO = tint;
	ALPHA = fog * edge * (0.75 + 0.25 * noise(UV * vec2(14.0, 8.0)));
}
