shader_type spatial;
// Expanding brass-gear shockwave: a thick rim, a soft fill, and a ring of gear teeth.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;

uniform vec4 color : source_color = vec4(1.0, 0.8, 0.4, 1.0);
uniform float thickness : hint_range(0.0, 0.5) = 0.25;
uniform float fill : hint_range(0.0, 1.0) = 0.15;
uniform float pulse : hint_range(0.0, 1.0) = 0.0;
uniform float teeth : hint_range(0.0, 1.0) = 1.0;

void fragment() {
	vec2 uv = UV - vec2(0.5);
	float d = length(uv) * 2.0;
	float a = atan(uv.y, uv.x);
	float rim = smoothstep(1.0 - thickness, 1.0 - thickness * 0.4, d) * (1.0 - smoothstep(0.97, 1.0, d));
	float body = (1.0 - smoothstep(0.0, 0.97, d)) * fill;
	float tooth = smoothstep(0.6, 1.0, sin(a * 16.0)) * smoothstep(0.82, 0.92, d) * (1.0 - smoothstep(1.0, 1.06, d));
	float tick = step(0.94, fract(a / TAU * 24.0)) * smoothstep(0.9, 0.95, d) * (1.0 - smoothstep(0.99, 1.0, d));
	float glow = (rim * 1.2 + body + tooth * teeth + tick * 0.6) * (1.0 - pulse * 0.35 * (0.5 + 0.5 * sin(TIME * 8.0)));
	ALBEDO = color.rgb * (1.0 + rim * 1.6 + tooth * 0.8);
	ALPHA = clamp(glow * color.a, 0.0, 1.0);
}
