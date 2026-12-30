// The screws' heads of Modern IAF's F-16 cockpits (cockpit3d_details.gd): the lit paint below multiplied
// by how much brighter or darker than paint the sheet is there, so a mark has its panel's light, shade and night.
shader_type spatial;
render_mode blend_mul, unshaded, fog_disabled, depth_draw_never, cull_disabled;

uniform sampler2D sheet : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
const float PAINT = 0.035;  // the panels' paint

void fragment() {
	vec4 c = texture(sheet, UV);
	ALBEDO = mix(vec3(1.0), c.rgb / PAINT, c.a);
}
