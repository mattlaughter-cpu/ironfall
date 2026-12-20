shader_type spatial;
render_mode cull_disabled;
// Jungle back-alleys: worn cobbles (photographic PBR), half buried in grit and mud, broken at
// the edges so they bleed into the rubble instead of reading as a paved road.

#include "res://shaders/noise.gdshaderinc"
#include "res://shaders/pbr.gdshaderinc"

uniform sampler2D cob_alb : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D cob_nor : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D cob_arm : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D mud_alb : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D mud_nor : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D mud_arm : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float seed = 0.0;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = wpos.xz;
	float across = UV.x;
	float edge = abs(across - 0.5) * 2.0;
	float rag = fbm(p * 0.35 + seed) * 0.55 + vnoise(p * 1.7 + seed) * 0.25;
	if (edge > 0.35 + rag) {
		discard;
	}
	vec2 cuv = p / 2.6;
	float m = tile_mask(cuv);
	vec3 alb = tex_var(cob_alb, cuv, m).rgb * vec3(0.52, 0.42, 0.34);
	vec3 arm = tex_var(cob_arm, cuv, m).rgb;
	vec3 tn = nrm_var(cob_nor, cuv, m);
	alb = desaturate(alb, 0.12) * (0.72 + 0.32 * fbm(p * 0.045));
	alb = mix(alb, alb * vec3(1.08, 0.92, 0.78), 0.2);

	// Grit and mud drifted over the stones, heavier toward the ragged edges, joints first.
	float grit = smoothstep(0.55, 0.8, fbm(p * 0.5 + seed * 2.0) + edge * 0.45);
	grit = clamp(grit * 1.3 - arm.r * 0.4 + 0.1, 0.0, 1.0);
	vec2 muv = p / 3.0;
	vec3 malb = texture(mud_alb, muv).rgb * vec3(0.7, 0.64, 0.58);
	alb = mix(alb, malb, grit);
	arm = mix(arm, texture(mud_arm, muv).rgb, grit);
	tn = normalize(mix(tn, texture(mud_nor, muv).rgb * 2.0 - 1.0, grit));

	// Puddles catching the lamplight.
	float puddle = smoothstep(0.7, 0.78, fbm(p * 0.22 + seed * 5.0) + (1.0 - arm.r) * 0.08) * (1.0 - edge);
	alb *= mix(1.0, 0.6, puddle);
	tn = flatten_n(tn, puddle);
	float gloss = puddle * puddle;

	vec3 nw = perturb(vec3(0.0, 1.0, 0.0), wpos, cuv, tn);
	NORMAL = normalize((VIEW_MATRIX * vec4(nw, 0.0)).xyz);
	ALBEDO = alb;
	AO = arm.r;
	AO_LIGHT_AFFECT = 0.35;
	ROUGHNESS = mix(arm.g, 0.2, gloss);
	SPECULAR = mix(0.45, 0.5, gloss);
}
