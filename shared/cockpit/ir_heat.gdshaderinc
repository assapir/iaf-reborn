// The heat (black 0 to white 1) in an infrared camera's picture (terrain/heat.gdshaderinc: R before sunrise, G at
// midday), blended by `day` (time_of_day.gd heat_day). What has no heat of its own keeps its colour, so its B is over
// 0 or, black paint and bare metal, all three are 0 (no surface's heat is, nor the sky's): the vehicles, the aircraft,
// the smoke and the flames are warm, the brighter the hotter. The camera's automatic
// gain lifts the weak contrast of the hours when the surfaces' heat crosses (inferred).
uniform float day = 0.5;

float heat(vec3 screen) {
	vec3 c = pow(screen, vec3(2.2));
	float object = max(smoothstep(0.0, 0.002, c.b), 1.0 - smoothstep(0.0, 0.01, max(c.r, c.g)));
	float gain = 1.15 + 3.0 * day * (1.0 - day);
	float ground = (mix(c.r, c.g, day) - 0.42) * gain + 0.42;
	return clamp(mix(ground, 0.6 + 0.6 * dot(c, vec3(0.3, 0.59, 0.11)), object), 0.0, 1.0);
}
