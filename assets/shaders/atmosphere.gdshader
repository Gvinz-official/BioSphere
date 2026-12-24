shader_type spatial;
// Soft atmospheric halo: strongest at the planet's limb, fading out both
// toward the centre and toward the outer edge, so the shell has no outline.
render_mode unshaded, blend_add, depth_draw_never, cull_back;

uniform vec4 tint : source_color = vec4(0.35, 0.6, 1.0, 1.0);
uniform float intensity : hint_range(0.0, 3.0) = 1.0;
uniform float flash = 0.0;

void fragment() {
	float facing = clamp(dot(normalize(NORMAL), VIEW), 0.0, 1.0);
	// facing² falls linearly toward the shell's silhouette on screen.
	float outer = pow(clamp(facing * facing / 0.28, 0.0, 1.0), 1.6);
	float rim = pow(1.0 - facing, 2.4) * outer * 4.2;
	vec3 col = tint.rgb * rim * intensity + vec3(0.8, 0.85, 1.0) * flash * (0.3 + rim) * outer;
	ALBEDO = col;
}
