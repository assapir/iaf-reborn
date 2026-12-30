// The 3D cockpit's baked light and relief (cockpit3d.gd _setup_baked_light): each opaque part drawn again over
// itself, the framebuffer multiplied by
//   - the ambient occlusion baked on its UV2 (tools/f16d/cockpit3d.py bake_light), `strength` of it;
//   - the relief of its texture sheet: the sheet's brightness taken as height (the white labels and screw heads stand
//     up, the dark seams sink), lit from above and behind the pilot (the canopy), up to `relief` brighter or darker.
// cull_back becomes the part's own cull mode; `clip` keeps an alpha-scissored part's cut-outs.
shader_type spatial;
render_mode blend_mul, unshaded, fog_disabled, depth_draw_never, cull_back;

uniform sampler2D light : hint_default_white, filter_linear_mipmap;
uniform sampler2D sheet : hint_default_white, filter_linear_mipmap_anisotropic;
uniform bool clip = false;
// Modern IAF's F-16s (cockpit3d_details.gd): `worn` (0 or 1) of `wear` on the UV2: r the plate's own grey and the thin
// shade beside a box (0.5 = the sheet's), g dust, b paint worn off; `grain` the paint's scuffs, tiling. On the paint
// only (`paint` x the sheet), never on a label.
uniform float worn = 0.0;
uniform sampler2D wear : filter_linear_mipmap;
uniform sampler2D grain : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform vec3 paint : source_color = vec3(1.0);
const float GRAIN_TILES = 37.0;  // one tile some 15 cm wide
const vec3 DUST = vec3(0.115, 0.108, 0.095);
uniform vec3 bare = vec3(0.12, 0.118, 0.113);  // what the worn paint shows: metal, or the primer
uniform float strength = 0.85;
uniform float relief = 0.0;
// Modern IAF's daylight look (cockpit3d.gd _look_passes): `deep` (0 to 1) of a deeper occlusion, and of the light's
// falling off toward the floor: whole at floor_y.x (m, the model's height), `floor_k` left at floor_y.y. `height_row`
// turns a part's vertex into the model's height.
uniform float deep = 0.0;
uniform vec2 floor_y = vec2(0.0, -1.0);
uniform bool printed = false;
uniform float floor_k = 0.25;
instance uniform vec4 height_row = vec4(0.0, 1.0, 0.0, 0.0);
varying float shaded;

varying vec3 sky;  // the light's direction, view space

void vertex() {
	shaded = mix(1.0, mix(floor_k, 1.0, smoothstep(floor_y.y, floor_y.x, dot(height_row, vec4(VERTEX, 1.0)))), deep);
	sky = normalize((MODELVIEW_MATRIX * vec4(0.0, 1.0, 0.5, 0.0)).xyz);  // up and aft (the model's +z)
}

float height(vec2 uv) {
	return dot(texture(sheet, uv).rgb, vec3(0.3, 0.59, 0.11));
}

void fragment() {
	vec4 own = texture(sheet, UV);
	if (clip && own.a < 0.5) {
		discard;
	}
	float open = texture(light, UV2).r;
	float k = mix(1.0, open, strength) * mix(1.0, smoothstep(0.0, 0.6, open), deep) * shaded;
	// The sheets print white on black, 50 to 1; paint is some 15 to 1: a dark grey under a white a little less bright.
	k *= mix(1.0, mix(1.5, 0.85, smoothstep(0.0, 0.6, height(UV))), deep * float(printed));
	if (relief > 0.0) {
		// The sheet's u and v directions on the surface (view space), from the screen derivatives.
		vec3 dp1 = dFdx(VERTEX);
		vec3 dp2 = dFdy(VERTEX);
		vec2 duv1 = dFdx(UV);
		vec2 duv2 = dFdy(UV);
		vec3 n = normalize(NORMAL);
		vec3 t = cross(dp2, n) * duv1.x + cross(n, dp1) * duv2.x;
		vec3 b = cross(dp2, n) * duv1.y + cross(n, dp1) * duv2.y;
		float m = inversesqrt(max(max(dot(t, t), dot(b, b)), 1e-20));
		// One screen pixel's step on the sheet (at least a texel): the relief at the size it is drawn.
		vec2 texel = max(1.0 / vec2(textureSize(sheet, 0)), fwidth(UV));
		vec2 g = vec2(height(UV + vec2(texel.x, 0.0)), height(UV + vec2(0.0, texel.y)));
		if (worn > 0.0) {  // from here to the next step, twice: two reads fewer, which pay for the wear's
			g = (g - dot(own.rgb, vec3(0.3, 0.59, 0.11))) * 2.0;
		} else {
			g -= vec2(height(UV - vec2(texel.x, 0.0)), height(UV - vec2(0.0, texel.y)));
		}
		// The slope tilts the normal against the height's rise: the faces toward the light brighten.
		float lit = -(g.x * dot(t * m, sky) + g.y * dot(b * m, sky));
		k *= clamp(1.0 + relief * lit, 1.0 - relief, 1.0 + relief);
	}
	vec3 tint = vec3(1.0);
	if (worn > 0.0) {
		vec3 raw = own.rgb;  // exactly as the part draws it: a near-black's error would tint the wear
		raw = mix(raw / 12.92, pow((raw + 0.055) / 1.055, vec3(2.4)), step(0.04045, raw));
		vec3 a = max(raw * paint, vec3(0.0008));
		vec3 w = texture(wear, UV2).rgb;
		float g = texture(grain, UV2 * GRAIN_TILES).r * 2.0 - 1.0;
		vec3 t = a * (w.r * 2.0) * (1.0 + 0.4 * g);
		t = mix(t, DUST, clamp(w.g * (1.0 + g), 0.0, 1.0));
		t = mix(t, bare, w.b * smoothstep(-0.35, 0.25, g));
		float hi = max(a.r, max(a.g, a.b));
		float lo = min(a.r, min(a.g, a.b));
		float painted = (1.0 - smoothstep(0.12, 0.25, hi)) * (1.0 - smoothstep(0.35, 0.6, (hi - lo) / hi));
		tint = mix(tint, min(t / a, vec3(8.0)), painted * worn);
	}
	ALBEDO = k * tint;
}
