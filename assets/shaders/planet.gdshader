shader_type spatial;
// Low-poly planet surface. Vertex colour = albedo; vertex alpha = lava mask.

uniform float lava_strength : hint_range(0.0, 4.0) = 1.5;
uniform float pulse_speed = 1.2;
uniform bool animate = true;

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.9;
	float pulse = animate ? 0.85 + 0.15 * sin(TIME * pulse_speed) : 1.0;
	EMISSION = COLOR.rgb * COLOR.a * lava_strength * pulse;
}
