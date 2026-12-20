shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
// Ground cone: two edge rays + far arc, faint fill. Local -Z is forward after look_at.

uniform vec4 color : source_color = vec4(1.0, 0.55, 0.2, 0.95);
uniform float half_angle = 0.35;
uniform float fill = 0.07;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float fwd = -p.y;
	float side = p.x;
	float r = length(p);
	float ang = atan(side, fwd);
	float mask = step(0.0, fwd) * step(r, 1.02) * step(abs(ang), half_angle);
	float rim = smoothstep(1.0, 0.93, r) * smoothstep(0.84, 0.92, r);
	float ray = (1.0 - smoothstep(0.0, 0.035, half_angle - abs(ang))) * smoothstep(0.06, 0.14, r);
	float body = (1.0 - r) * fill * (1.0 - abs(ang) / max(half_angle, 0.05));
	float cr = fract(r * 3.2 - TIME * 0.7);
	float chev = smoothstep(0.10, 0.03, abs(cr - 0.45)) * (1.0 - abs(ang) / max(half_angle, 0.05)) * 0.28;
	chev *= smoothstep(0.12, 0.25, r) * (1.0 - smoothstep(0.82, 0.95, r));
	ALBEDO = color.rgb;
	ALPHA = clamp(rim + ray * 0.9 + body + chev, 0.0, 1.0) * color.a * mask;
}
