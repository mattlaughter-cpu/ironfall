shader_type spatial;
render_mode unshaded, cull_front, depth_draw_never, blend_mix, shadows_disabled, world_vertex_coords;
// Second pass: an inverted hull pushed out along the normals in world units, so the target gets a
// glowing halo around its silhouette whatever its scale. Blended (not added) so overlapping parts
// don't stack into a blob.
uniform vec3 color : source_color = vec3(1.0, 0.35, 0.15);
uniform float width = 0.09;
uniform float strength = 1.0;

void vertex() {
	VERTEX += normalize(NORMAL) * width;
}

void fragment() {
	float pulse = 0.8 + 0.2 * sin(TIME * 5.0);
	ALBEDO = color * 1.5 * pulse;
	ALPHA = 0.85 * strength;
}
