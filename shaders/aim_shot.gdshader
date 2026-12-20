shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
// Ground skillshot: thin corridor with edge rails, faint fill, marching chevrons, arrow tip.
// UV.x = width, UV.y = along the shot (0 at caster, 1 at tip).

uniform vec4 color : source_color = vec4(0.45, 0.82, 1.0, 0.95);
uniform float fill = 0.10;
uniform float chevrons = 1.0;
uniform float tip = 1.0;
uniform float thin = 0.0; // 1 = hairline path instead of a hit-box

void fragment() {
	float x = UV.x * 2.0 - 1.0;
	float y = UV.y;
	float ax = abs(x);
	float fade = smoothstep(0.0, 0.05, y) * (1.0 - smoothstep(0.97, 1.0, y));
	float a = 0.0;
	if (thin > 0.5) {
		float rail = smoothstep(0.22, 0.05, ax);
		float dash = step(0.35, fract(y * 10.0 - TIME * 1.4));
		a = rail * 0.55 * dash * fade;
	} else {
		float rail = smoothstep(1.0, 0.90, ax) * smoothstep(0.72, 0.86, ax);
		float body = (1.0 - ax) * fill;
		float chev = 0.0;
		if (chevrons > 0.5) {
			float cy = fract(y * 4.5 - TIME * 0.85);
			float wing = 0.48 - ax * 0.28;
			chev = smoothstep(0.10, 0.03, abs(cy - wing)) * (1.0 - ax) * 0.45;
			chev *= smoothstep(0.10, 0.22, y) * (1.0 - smoothstep(0.78, 0.92, y));
		}
		float head = 0.0;
		if (tip > 0.5) {
			float t = clamp((y - 0.84) / 0.16, 0.0, 1.0);
			float w = 1.0 - t;
			head = step(0.84, y) * (1.0 - smoothstep(w - 0.06, w + 0.02, ax));
			head *= 0.85;
		}
		a = (rail * 0.95 + body + chev + head) * fade;
	}
	ALBEDO = color.rgb;
	ALPHA = clamp(a, 0.0, 1.0) * color.a;
}
