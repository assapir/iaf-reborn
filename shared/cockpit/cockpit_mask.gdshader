// Hides the flight's world where the cockpit covers it (cockpit_origin.gd mask()): solid geometry at the near plane, in
// the depth pre-pass, at the pixels where the cockpit's picture, drawn before this view, is opaque. The composite
// (cockpit_composite.gdshader) lays the cockpit over them whole, before the auto exposure, so nothing seen changes; the
// ground, the scenery and the sky behind the panel are no longer shaded (docs/rendering.md §1.10).
shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled, shadows_disabled;

uniform sampler2D cockpit : filter_nearest;
// The world is kept this far under the cockpit's edges, of the view's size and at least EDGE_PX pixels: the engines'
// heat haze (afterburner.gd: a bend of up to 0.003) and the half-size clouds read there.
const float EDGE = 0.004;
const float EDGE_PX = 8.0;

void vertex() {
	// QuadMesh 1 × 1 -> the whole screen, never culled (extra_cull_margin).
	POSITION = vec4(VERTEX.xy * 2.0, 1.0, 1.0);
}

void fragment() {
	vec2 e = max(vec2(EDGE), EDGE_PX / VIEWPORT_SIZE);
	for (int i = 0; i < 9; i++) {
		if (textureLod(cockpit, SCREEN_UV + e * vec2(float(i % 3 - 1), float(i / 3 - 1)), 0.0).a < 1.0) {
			discard;
		}
	}
	ALBEDO = vec3(0.0);
}
