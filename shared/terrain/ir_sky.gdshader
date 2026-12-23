// Modern IAF's sky in an infrared picture (terrain_view.gd _sensor_look; docs/rendering.md §8.4): cold overhead, the air's
// own heat at the horizon and under it, where the ground fades into it. R, G as heat.gdshaderinc; B 0.
shader_type sky;

uniform vec2 air = vec2(0.38);
// Not an object's full black (cockpit/ir_heat.gdshaderinc).
const vec2 COLD = vec2(0.02);

void sky() {
	// The path through the air shortens as 1 / sin(elevation) (the 2 % is inferred).
	COLOR = vec3(mix(COLD, air, 1.0 - exp(-0.02 / max(EYEDIR.y, 1e-4))), 0.0);
}
