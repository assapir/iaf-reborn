// Modern IAF: a person in an infrared picture, warm by day and by night (docs/ai.md §15.4; the level inferred). An
// overlay over the body's own material, drawn only for an infrared camera (terrain/heat.gdshaderinc).
shader_type spatial;
render_mode unshaded, shadows_disabled;

#include "res://shared/terrain/heat.gdshaderinc"

uniform float warmth = 0.5;

void vertex() {
	if (!ir_camera(CAMERA_VISIBLE_LAYERS)) {
		POSITION = vec4(2.0, 2.0, 2.0, 1.0);  // outside the view: nothing drawn
	} else {
		POSITION = PROJECTION_MATRIX * (MODELVIEW_MATRIX * vec4(VERTEX, 1.0));
	}
}

void fragment() {
	ALBEDO = vec3(warmth);
}
