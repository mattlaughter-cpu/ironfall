shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
// Ground ring: team selection circles, range indicators, ability telegraphs.

uniform vec4 color : source_color = vec4(0.25, 0.62, 1.0, 1.0);
uniform float thickness = 0.08;
uniform float fill = 0.0;
uniform float pulse = 0.0;
uniform float dash = 0.0;

void fragment() {
	vec2 uv = UV * 2.0 - 1.0;
	float r = length(uv);
	float ring = smoothstep(1.0, 1.0 - thickness * 0.4, r) * smoothstep(1.0 - thickness * 1.6, 1.0 - thickness, r);
	if (dash > 0.0) {
		float a = atan(uv.y, uv.x);
		ring *= step(0.5, fract(a / 6.2831 * dash + TIME * 0.2));
	}
	float inside = smoothstep(1.0, 0.0, r) * fill;
	float p = 1.0 + sin(TIME * 6.0) * pulse;
	ALBEDO = color.rgb * p;
	ALPHA = clamp(ring + inside, 0.0, 1.0) * color.a;
}
