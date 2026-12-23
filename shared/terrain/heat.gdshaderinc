// Modern IAF's infrared pictures (terrain_view.gd _sensor_look; docs/rendering.md §8.4): a camera without the visible
// light's layer (night_lights.gd LAYER) draws a surface's heat instead of its lit colour, black 0 to white 1: R its
// heat before sunrise, G at midday, B 0. The video's pass blends the two by the hour (cockpit/ir_heat.gdshaderinc).
// The order of the surfaces is the sources'; the numbers are ours (inferred).
const uint VISIBLE_LIGHT = 0x40000u;
const vec2 IR_WATER = vec2(0.62, 0.1);  // hardly changes: warmer than the land at night, colder by day
const vec2 IR_PAVED = vec2(0.6, 0.78);  // stores the sun: warm by day and by night
const vec2 IR_ROOF = vec2(0.24, 0.8);  // open to the sky
const vec2 IR_WALL = vec2(0.58, 0.5);
const vec2 IR_TREE = vec2(0.54, 0.2);  // near the air's temperature
const vec2 IR_CLOUD = vec2(0.12, 0.15);

bool ir_camera(uint layers) {
	return (layers & VISIBLE_LIGHT) == 0u;
}

float ir_luma(vec3 c) {
	return dot(c, vec3(0.2126, 0.7152, 0.0722));
}

// Open ground by its colour: pale dry soil swings most (the coldest at night, hot by day), dark ground less; green is
// a crop's or a tree's; pale and grey, not tan, the photo's own roads, runways and yards.
vec2 ir_ground(vec3 c) {
	float luma = ir_luma(c);
	float pale = 1.0 - exp(-4.0 * luma);
	float green = smoothstep(0.0, 0.015, c.g - max(c.r, c.b));
	float grey = smoothstep(0.06, 0.12, luma) * (1.0 - smoothstep(0.1, 0.3, 1.0 - c.b / max(c.r, 1e-3))) * (1.0 - green);
	return mix(vec2(0.42 - 0.34 * pale + 0.08 * green, 0.4 + 0.4 * pale - 0.2 * green), IR_PAVED, 0.7 * grey);
}

// The surface drawn as its heat `h`, unlit.
void ir_surface(vec2 h, inout vec3 colour, inout float gloss, out vec3 glow) {
	colour = vec3(0.0);
	gloss = 0.0;
	glow = vec3(clamp(h, vec2(0.03), vec2(1.0)), 0.0);  // never the full black: an object's
}
