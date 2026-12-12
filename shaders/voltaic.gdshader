shader_type spatial;
render_mode blend_add, depth_draw_never, cull_back, unshaded, shadows_disabled;
// Voltaic Barrier: an electric shell. Bright fresnel rim, crawling lightning veins and a
// hexagonal lattice that flickers; `strength` fades the whole thing in and out.

#include "res://shaders/noise.gdshaderinc"

uniform vec3 tint : source_color = vec3(0.5, 0.85, 1.0);
uniform float strength = 1.0;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 1.8);
	vec2 uv = wpos.xz * 0.9;
	// Lightning veins: thin ridges of animated noise.
	float n = vnoise(uv + vec2(TIME * 2.3, -TIME * 1.7)) + 0.5 * vnoise(uv * 2.3 - TIME * 3.1);
	float veins = pow(clamp(1.0 - abs(n - 0.75) * 4.0, 0.0, 1.0), 8.0);
	// Hex lattice.
	vec2 h = wpos.xz * 2.2;
	h.x += mod(floor(h.y), 2.0) * 0.5;
	vec2 g = abs(fract(h) - 0.5);
	float lattice = smoothstep(0.42, 0.5, max(g.x, g.y)) * (0.5 + 0.5 * step(0.6, hash12(floor(h) + floor(TIME * 8.0))));
	float flick = 0.85 + 0.15 * sin(TIME * 47.0);
	vec3 col = tint * (fres * 1.4 + veins * 2.4 + lattice * 0.4) * flick;
	ALBEDO = col * strength;
	EMISSION = col * strength * 1.6;
}
