// Ours (docs/f15i.md §4.6): the F-15I's TGT IR format's picture: the game's view from the pod as the pod's infrared
// video, monochrome white-hot. The heat is inferred from the view as the HUD's FLIR picture's (hud_flir.gdshader): the
// brightness, the sky's and the water's blue cold (a clear sky black, as the F-15I HUD raster's).
shader_type canvas_item;

float heat(vec3 c) {
	float cold = smoothstep(0.0, 0.06, c.b - max(c.r, c.g));
	return dot(c, vec3(0.3, 0.59, 0.11)) * (1.0 - cold);
}

void fragment() {
	float t = clamp((heat(texture(TEXTURE, UV).rgb) - 0.15) * 1.5, 0.0, 1.0);
	COLOR = vec4(vec3(t), 1.0);
}
