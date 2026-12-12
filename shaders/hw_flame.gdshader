shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
// Thruster flame on a unit cone (wide end at local y = +0.5, tip at -0.5): white-hot at the
// nozzle, orange then red toward a ragged, flickering tip.

#include "res://shaders/noise.gdshaderinc"

uniform vec4 hot : source_color = vec4(1.0, 0.95, 0.8, 1.0);
uniform vec4 mid : source_color = vec4(1.0, 0.55, 0.15, 1.0);
uniform vec4 tip : source_color = vec4(0.85, 0.18, 0.05, 1.0);
uniform float intensity = 2.4;

varying vec3 lp;

void vertex() {
	lp = VERTEX;
}

void fragment() {
	float along = clamp(0.5 - lp.y, 0.0, 1.0);
	float ang = atan(lp.z, lp.x);
	float n = vnoise(vec2(ang * 2.0 + 3.0, along * 5.0 - TIME * 9.0));
	float n2 = vnoise(vec2(ang * 4.0 + 11.0, along * 9.0 - TIME * 15.0));
	vec3 c = mix(hot.rgb, mid.rgb, smoothstep(0.0, 0.35, along));
	c = mix(c, tip.rgb, smoothstep(0.4, 0.9, along));
	float edge = abs(dot(NORMAL, VIEW));
	float a = (1.0 - along) * (0.45 + 0.8 * n * n2) * (0.35 + 0.65 * edge);
	a *= 1.0 - smoothstep(0.55, 1.0, along + (n - 0.5) * 0.35);
	ALBEDO = c * intensity;
	ALPHA = clamp(a, 0.0, 1.0);
}
