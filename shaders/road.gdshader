shader_type spatial;
render_mode cull_back;
// Old Victorian carriage road: granite setts laid across the road (photographic PBR set),
// brass-capped tram rails, mud washed onto the shoulders, shell scorch and rain puddles that
// settle into the joints first. UV.x runs across the road (0..1), UV.y along it in metres.

#include "res://shaders/noise.gdshaderinc"
#include "res://shaders/pbr.gdshaderinc"

uniform sampler2D sett_alb : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D sett_nor : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D sett_arm : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D mud_alb : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D mud_nor : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D mud_arm : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float road_width = 11.0;
uniform float seed = 0.0;
uniform float sett_scale = 2.6;   // metres per texture tile
uniform vec3 sett_tint : source_color = vec3(0.92, 0.9, 0.9);

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = wpos.xz;
	float across = UV.x;
	float along = UV.y;
	// Road-space coordinates so the setts run square to the road on every lane angle.
	vec2 rp = vec2(across * road_width, along + seed * 13.0);
	vec2 suv = rp / sett_scale;
	float m = tile_mask(suv);
	vec3 alb = tex_var(sett_alb, suv, m).rgb * sett_tint;
	vec3 arm = tex_var(sett_arm, suv, m).rgb;
	vec3 tn = nrm_var(sett_nor, suv, m);
	// Large-scale tone drift so long straights don't read as one repeated photo.
	float macro = fbm(p * 0.045 + seed);
	alb *= 0.82 + macro * 0.36;
	alb = mix(alb, desaturate(alb, 0.6) * vec3(0.95, 0.97, 1.02), 0.35);

	// Mud and grit washed onto the shoulders and into patches.
	float shoulder = smoothstep(0.16, 0.0, min(across, 1.0 - across));
	float mud_n = fbm(p * 0.09 + seed * 2.0);
	float mud = clamp(smoothstep(0.55, 0.7, mud_n) + shoulder * smoothstep(0.25, 0.6, fbm(p * 0.35)), 0.0, 1.0);
	// Mud fills the joints before it covers the stones (low AO = joint).
	mud = smoothstep(0.0, 1.0, clamp(mud * 1.4 - arm.r * 0.5 + 0.1, 0.0, 1.0));
	vec2 muv = p / 3.2;
	vec3 malb = texture(mud_alb, muv).rgb * vec3(0.72, 0.66, 0.6);
	vec3 marm = texture(mud_arm, muv).rgb;
	vec3 mtn = texture(mud_nor, muv).rgb * 2.0 - 1.0;
	alb = mix(alb, malb, mud);
	arm = mix(arm, marm, mud);
	tn = normalize(mix(tn, mtn, mud));

	// Brass-capped tram rails down the middle of every old road.
	float rail = 0.0;
	float groove = 0.0;
	for (int i = 0; i < 2; i++) {
		float x = 0.5 + (float(i) - 0.5) * 0.13;
		rail = max(rail, smoothstep(0.009, 0.004, abs(across - x)));
		groove = max(groove, smoothstep(0.006, 0.002, abs(across - x - 0.011)));
	}
	float rail_break = step(0.18, vnoise(vec2(along * 0.08, seed)));
	rail *= rail_break * (1.0 - mud * 0.7);
	groove *= rail_break;
	alb = mix(alb, vec3(0.015), groove);
	vec3 steel = mix(vec3(0.55, 0.53, 0.5), vec3(0.62, 0.48, 0.3), smoothstep(0.4, 0.7, vnoise(vec2(along * 0.6, seed + across * 40.0))));
	alb = mix(alb, steel, rail);
	tn = flatten_n(tn, max(rail, groove));

	// Shell scorch and craters.
	float scorch = smoothstep(0.62, 0.86, fbm(p * 0.04 + 21.0 + seed));
	alb = mix(alb, alb * vec3(0.18, 0.17, 0.16), scorch * 0.75);
	float crater = smoothstep(0.74, 0.79, fbm(p * 0.11 + seed * 5.0));
	alb = mix(alb, alb * vec3(0.3, 0.28, 0.27), crater * 0.8);

	// Rain: puddles settle in the joints first, then spread over the setts in hollows.
	float wet_n = fbm(p * 0.16 + seed * 3.0 + 50.0);
	float joints = 1.0 - arm.r;
	// Damp joints darken but stay matte; only standing water (pool) turns glossy, and only where
	// the normal is already flat, so wet setts don't sparkle in the moonlight.
	float damp = smoothstep(0.55, 0.62, wet_n + joints * 0.2) * (1.0 - shoulder * 0.5);
	float pool = smoothstep(0.66, 0.74, wet_n + crater * 0.2);
	alb *= mix(1.0, 0.62, damp);
	alb *= mix(1.0, 0.62, pool);
	tn = flatten_n(tn, pool + damp * 0.15);
	float gloss = pool * pool;

	vec3 nw = perturb(vec3(0.0, 1.0, 0.0), wpos, suv, tn);
	NORMAL = normalize((VIEW_MATRIX * vec4(nw, 0.0)).xyz);
	ALBEDO = alb;
	AO = arm.r;
	AO_LIGHT_AFFECT = 0.35;
	ROUGHNESS = clamp(mix(mix(arm.g, 0.92, scorch * 0.5) - damp * 0.12, 0.2, gloss) - rail * 0.45, 0.04, 1.0);
	METALLIC = rail * 0.85;
	SPECULAR = mix(0.45, 0.5, gloss);
}
