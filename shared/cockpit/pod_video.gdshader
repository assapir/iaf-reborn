// Ours (docs/rendering.md §8.4, modern-iaf/docs/research/pods.md §3.5): an infrared or a television picture's pass,
// monochrome: the targeting pod's video (terrain_view.gd _update_eo_view: one pass that every pod format draws), the
// F-35I's DAS video on its display and in the helmet. `video` the mode (iaf_avionics::eo::VIDEO): 0 the FLIR
// white-hot, 1 black-hot, 2 the CCD television (the view's brightness in grey).
shader_type canvas_item;

#include "res://shared/cockpit/ir_heat.gdshaderinc"

uniform int video = 0;
uniform vec3 tint = vec3(1.0);
// The helmet's VIDEO BRT and CONT.
uniform float level = 0.0;
uniform float contrast = 1.0;
// The picture is the viewport's own (the DAS format's), else the node's texture.
uniform bool from_screen = false;
// The cockpit's picture over the helmet's video (cockpit_origin.gd, its alpha): the cameras look out of the jet.
uniform sampler2D cockpit : hint_default_transparent, filter_linear;
uniform sampler2D screen : hint_screen_texture, filter_linear;

void fragment() {
	vec3 c = from_screen ? textureLod(screen, SCREEN_UV, 0.0).rgb : texture(TEXTURE, UV).rgb;
	float t = dot(c, vec3(0.3, 0.59, 0.11));
	if (video != 2) {
		t = clamp((heat(c) - 0.5) * contrast + 0.5 + level, 0.0, 1.0);
	}
	COLOR = vec4(tint * (video == 1 ? 1.0 - t : t), 1.0 - textureLod(cockpit, SCREEN_UV, 0.0).a);
}
