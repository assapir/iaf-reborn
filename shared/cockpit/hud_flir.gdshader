// Ours, Modern IAF's F-16s: the navigation pod's FLIR picture on the HUD (shared/weapons/nav_pod.gd; modern-iaf/docs/
// weapons.md §7.4), drawn under the HUD's symbols in the HUD's green and inside the combiner glass
// (hud_glass.gdshaderinc): the infrared picture of the HUD's part of the view (terrain_view.gd _update_ir_view), then
// the FLIR format's polarity, gain and level.
shader_type canvas_item;

#include "res://shared/cockpit/hud_glass.gdshaderinc"

#include "res://shared/cockpit/ir_heat.gdshaderinc"

// The picture and its place on the screen (UV: x, y, width, height).
uniform sampler2D picture : filter_linear;
uniform vec4 region = vec4(0.0, 0.0, 1.0, 1.0);
uniform float gain = 1.0;
uniform float level = 0.0;
uniform bool black_hot = false;
// The picture's strength over the scene (the HUD's brightness), and its curve: above 1 the cool ground fades through
// to the view behind the combiner and the warm stands out (the F-15I's raster; 1 the F-16s').
uniform float strength = 0.8;
uniform float curve = 1.0;
uniform vec3 colour : source_color = vec3(0.42, 1.0, 0.36);

void fragment() {
	if (!on_glass(SCREEN_UV)) {
		discard;
	}
	float t = heat(texture(picture, (SCREEN_UV - region.xy) / region.zw).rgb);
	t = clamp((t - level) * gain + 0.5 * (1.0 - gain), 0.0, 1.0);
	if (black_hot) {
		t = 1.0 - t;
	}
	COLOR = vec4(colour, pow(t, curve) * strength);
}
