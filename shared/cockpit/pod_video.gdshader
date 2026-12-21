// Ours (modern-iaf/docs/research/pods.md §3.5, docs/f15i.md §4.6): the targeting pod's video, monochrome, from the
// game's view from the pod (terrain_view.gd _update_eo_view: one pass that every pod format draws). The FLIR's heat
// is inferred from the view as the HUD's FLIR picture's (hud_flir.gdshader): the brightness, the sky's and the water's
// blue cold (a clear sky black, as the F-15I HUD raster's). `video` the mode (iaf_avionics::eo::VIDEO): 0 the FLIR
// white-hot, 1 black-hot, 2 the CCD television (the view's brightness in grey).
shader_type canvas_item;

uniform int video = 0;

float heat(vec3 c) {
	float cold = smoothstep(0.0, 0.06, c.b - max(c.r, c.g));
	return dot(c, vec3(0.3, 0.59, 0.11)) * (1.0 - cold);
}

void fragment() {
	vec3 c = texture(TEXTURE, UV).rgb;
	float t = video == 2 ? dot(c, vec3(0.3, 0.59, 0.11)) : clamp((heat(c) - 0.15) * 1.5, 0.0, 1.0);
	COLOR = vec4(vec3(video == 1 ? 1.0 - t : t), 1.0);
}
