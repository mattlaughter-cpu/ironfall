shader_type spatial;
render_mode cull_back, shadows_disabled;
// Molten slag blob (Bellows): dark cooling crust broken by bright churning cracks of white-orange
// melt. Pattern from object-space position so it rolls with the spinning blob.

#include "res://shaders/noise.gdshaderinc"

uniform vec4 hot : source_color = vec4(1.0, 0.55, 0.12, 1.0);
uniform vec4 crust : source_color = vec4(0.09, 0.05, 0.035, 1.0);
uniform float glow = 7.0;

varying vec3 opos;

void vertex() {
	opos = VERTEX;
}

void fragment() {
	vec2 p = opos.xy * 3.1 + vec2(opos.z * 2.3, TIME * 0.7);
	float n = fbm(p);
	float n2 = fbm(opos.zx * 5.0 - vec2(TIME * 1.3, 0.0));
	float melt = smoothstep(0.46, 0.62, n + (n2 - 0.5) * 0.35);
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	vec3 white = vec3(1.0, 0.9, 0.6);
	vec3 h = mix(hot.rgb, white, smoothstep(0.75, 1.0, melt * n2 * 1.6));
	ALBEDO = mix(crust.rgb, h * 0.4, melt);
	ROUGHNESS = mix(0.85, 0.4, melt);
	METALLIC = 0.0;
	EMISSION = h * (melt * glow + rim * 1.6);
}
