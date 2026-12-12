shader_type spatial;
// Loose bricks: per-instance colour (MultiMesh COLOR) picks the brick (red stock, orange, sooty
// purple-brown, yellow London stock), with photographic grain and normals triplanar in mesh space,
// lighter chipped corners, and crusts of old lime mortar.

#include "res://shaders/noise.gdshaderinc"
#include "res://shaders/pbr.gdshaderinc"

uniform sampler2D grain_alb : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grain_nor : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 mortar : source_color = vec3(0.6, 0.57, 0.5);

varying vec3 lp;
varying vec3 ln;
varying vec3 tint;
varying float seed;

void vertex() {
	lp = VERTEX;
	ln = NORMAL;
	tint = COLOR.rgb;
	seed = COLOR.a;
}

void fragment() {
	vec3 n = normalize(ln);
	vec3 w = tri_weights(n, 4.0);
	vec3 tp = lp * 1.6 + seed * 17.0;
	float g = dot(tri_tex(grain_alb, tp, w).rgb, vec3(0.333));
	vec3 c = tint * (0.45 + g * 0.65);
	// Lime mortar crusted on some faces.
	float mort = smoothstep(0.62, 0.78, fbm(lp.xz * 4.0 + lp.y * 3.0 + seed * 9.0));
	c = mix(c, mortar * (0.8 + g * 0.4), mort * 0.75);
	// Soot on the underside and in the low parts.
	c *= mix(0.6, 1.0, smoothstep(-0.5, 0.3, n.y));
	vec3 nl = normalize(mix(n, tri_nrm(grain_nor, tp, n, w), 0.6));
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(mat3(MODEL_MATRIX) * nl), 0.0)).xyz);
	ALBEDO = c;
	ROUGHNESS = mix(0.82, 0.95, mort);
	SPECULAR = 0.35;
}
