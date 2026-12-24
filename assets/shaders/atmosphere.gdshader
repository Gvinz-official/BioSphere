shader_type spatial;
// Thin atmospheric rim: transparent in the centre, coloured at the limb.
render_mode unshaded, blend_add, depth_draw_never, cull_back;

uniform vec4 tint : source_color = vec4(0.35, 0.6, 1.0, 1.0);
uniform float intensity : hint_range(0.0, 3.0) = 1.0;
uniform float flash = 0.0;

void fragment() {
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.5);
	vec3 col = tint.rgb * rim * intensity + vec3(0.8, 0.85, 1.0) * flash * (0.3 + rim);
	ALBEDO = col;
}
