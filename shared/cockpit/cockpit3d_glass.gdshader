// A glass in Modern IAF's F-16 cockpits (cockpit3d_details.gd): what it mirrors, added over what is behind it. `room` is
// a still picture round the panel's middle, a mirror ball seen from aft (tools/f16d/details.py glass), in the model's frame.
shader_type spatial;
render_mode blend_premul_alpha, unshaded, fog_disabled, depth_draw_never, cull_back;

uniform sampler2D room : source_color, filter_linear_mipmap;
uniform mat4 at;  // the glass's frame -> the model's
uniform vec3 sky = vec3(0.0);  // the light, the cockpit's fill
uniform float strength = 1.0;
const vec3 CENTRE = vec3(0.0, 0.5, -3.52);  // where the picture was taken
const float BALL = 1.3;  // details.py BALL
const float REACH = 0.7;  // m: about as far as the pilot is
varying vec3 place;
varying vec3 facing;
varying vec3 eye;

void vertex() {
	place = (at * vec4(VERTEX, 1.0)).xyz;
	facing = mat3(at) * NORMAL;
	eye = (at * inverse(MODELVIEW_MATRIX) * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
}

void fragment() {
	vec3 n = normalize(facing);
	vec3 v = normalize(place - eye);
	n = dot(v, n) > 0.0 ? -n : n;
	vec3 r = reflect(v, n);
	// Where the ray meets a ball of that reach about the picture's centre.
	vec3 o = place - CENTRE;
	float b = dot(o, r);
	vec3 d = (o + r * (-b + sqrt(max(b * b - dot(o, o) + REACH * REACH, 0.0)))) / REACH;
	vec2 uv = 0.5 + vec2(-d.x, -d.y) / (max(1.0 + d.z, 0.1) * 2.0 * BALL);
	float g = 1.0 - clamp(-dot(v, n), 0.0, 1.0);
	float f = 0.04 + 0.96 * g * g * g * g * g;
	ALBEDO = texture(room, uv).rgb * sky * f * strength;
	ALPHA = 0.0;  // adds, and leaves the cockpit's own alpha as it is
}
