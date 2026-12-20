shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back, shadows_disabled;
// Overlay on every mesh of the targeted unit: a thin pulsing fresnel rim on the model's edges.
// (Additive and many meshes overlap, so it stays faint per mesh.)
uniform vec3 color : source_color = vec3(1.0, 0.35, 0.15);
uniform float strength = 1.0;

void fragment() {
	float f = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
	float pulse = 0.75 + 0.25 * sin(TIME * 5.0);
	ALBEDO = color * f * 0.55 * pulse * strength;
}
