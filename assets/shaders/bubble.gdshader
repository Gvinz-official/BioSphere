shader_type spatial;
// A distant universe: a clear bubble with a glowing rim and drifting sparks of
// color. Unlit, so it reads the same against any sky.
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled;

uniform vec3 color : source_color = vec3(1.0, 0.6, 0.85);
uniform vec3 inner_color : source_color = vec3(0.4, 0.9, 1.0);

void fragment() {
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float rim = pow(1.0 - facing, 3.0);
	float core = pow(facing, 6.0) * 0.18;
	ALBEDO = color * rim + inner_color * core;
	ALPHA = clamp(rim + core, 0.0, 1.0);
}
