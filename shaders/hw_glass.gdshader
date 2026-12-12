shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, shadows_disabled;
// Thin glass for capacitor tubes, gauge covers and fluid tanks: clear in the middle, bright at the
// rim, with a faint inner tint from whatever glows inside.

uniform vec4 tint : source_color = vec4(0.75, 0.88, 0.95, 1.0);
uniform vec4 glow : source_color = vec4(0.3, 0.7, 1.0, 1.0);
uniform float glow_energy = 0.5;

void fragment() {
	float f = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.2);
	ALBEDO = tint.rgb * 0.35;
	METALLIC = 0.0;
	ROUGHNESS = 0.04;
	SPECULAR = 1.0;
	ALPHA = clamp(0.1 + f * 0.8, 0.0, 0.9);
	EMISSION = glow.rgb * glow_energy * (0.25 + f);
}
