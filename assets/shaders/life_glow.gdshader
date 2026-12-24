shader_type spatial;
// Soft pulsing bioluminescent patches marking the first signs of life.
render_mode unshaded, blend_add, depth_draw_never;

uniform vec4 glow_color : source_color = vec4(0.25, 1.0, 0.7, 1.0);
uniform float strength = 1.0;
uniform bool animate = true;

varying float phase;

void vertex() {
	phase = INSTANCE_CUSTOM.x * 6.2831;
}

void fragment() {
	float pulse = animate ? 0.55 + 0.45 * sin(TIME * 1.6 + phase) : 1.0;
	ALBEDO = glow_color.rgb * strength * pulse;
}
