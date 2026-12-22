shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;
// Hard-light forcefield: a hex lattice with a bright rim and a rising scan band.

uniform vec3 tint : source_color = vec3(0.3, 0.6, 1.0);
uniform vec2 size = vec2(13.0, 3.6);
uniform float fade = 1.0;

float hex_edge(vec2 p) {
	vec2 r = vec2(1.0, 1.732);
	vec2 a = mod(p, r) - r * 0.5;
	vec2 b = mod(p - r * 0.5, r) - r * 0.5;
	vec2 g = dot(a, a) < dot(b, b) ? a : b;
	g = abs(g);
	return smoothstep(0.42, 0.5, max(g.x, dot(g, normalize(r))));
}

void fragment() {
	vec2 m = UV * size;
	float cell = hex_edge(m * 1.5);
	float scan = smoothstep(0.8, 1.0, sin(m.y * 2.2 - TIME * 4.0));
	float rim = max(smoothstep(0.25, 0.0, min(m.x, size.x - m.x)), smoothstep(0.18, 0.0, min(m.y, size.y - m.y)));
	float body = 0.34 + cell * 0.9 + scan * 0.25 + rim * 1.6;
	ALBEDO = tint * body * (0.9 + 0.1 * sin(TIME * 9.0 + m.x));
	ALPHA = fade;
}
