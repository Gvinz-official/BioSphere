shader_type spatial;
// Low-poly planet surface. Vertex colour = albedo; vertex alpha = lava mask.

uniform float lava_strength : hint_range(0.0, 4.0) = 1.5;
uniform float pulse_speed = 1.2;
uniform bool animate = true;

// Vertex colours are authored in sRGB, lighting works in linear light. Without
// this every biome looks bleached.
vec3 to_linear(vec3 c) {
	return mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045)));
}

void fragment() {
	vec3 surface = to_linear(COLOR.rgb);
	ALBEDO = surface;
	ROUGHNESS = 0.9;
	float pulse = animate ? 0.85 + 0.15 * sin(TIME * pulse_speed) : 1.0;
	EMISSION = surface * COLOR.a * lava_strength * pulse;
}
