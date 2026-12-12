shader_type spatial;
// Collapsed masonry: every chunk picks a material (broken concrete, brick, charred stone) from a
// per-instance hash and is textured triplanar from photographic PBR sets, with soot in the lows
// and dust settled on upward faces.

#include "res://shaders/noise.gdshaderinc"
#include "res://shaders/pbr.gdshaderinc"

uniform sampler2D rub_alb : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rub_nor : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rub_arm : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D brk_alb : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D brk_nor : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D brk_arm : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dust_alb : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float tex_scale = 0.42;   // texture tiles per metre
uniform float brick_share = 0.22;
uniform float charred_share = 0.16;

varying vec3 wpos;
varying vec3 wn;
varying float inst;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 o = NODE_POSITION_WORLD;
	inst = hash12(vec2(float(INSTANCE_ID) * 0.6180339 + o.x * 0.13, o.z * 0.17 + 3.7));
}

void fragment() {
	vec3 n = normalize(wn);
	vec3 p = wpos * tex_scale + vec3(inst * 17.0, 0.0, inst * 31.0);
	vec3 w = tri_weights(n, 4.0);
	bool brick = inst < brick_share;
	float charred = step(1.0 - charred_share, inst);
	vec3 alb;
	vec3 arm;
	vec3 nw;
	if (brick) {
		alb = tri_tex(brk_alb, p, w).rgb;
		arm = tri_tex(brk_arm, p, w).rgb;
		nw = tri_nrm(brk_nor, p, n, w);
		alb = desaturate(alb, 0.45) * vec3(0.92, 0.82, 0.78);
	} else {
		alb = tri_tex(rub_alb, p, w).rgb;
		arm = tri_tex(rub_arm, p, w).rgb;
		nw = tri_nrm(rub_nor, p, n, w);
		alb = desaturate(alb, 0.45) * vec3(0.9, 0.9, 0.92);
	}
	// Per-chunk tone so neighbouring slabs separate.
	alb *= 0.72 + fract(inst * 7.31) * 0.42;
	// Fire-blackened chunks.
	alb = mix(alb, alb * vec3(0.16, 0.14, 0.13), charred * 0.85);
	// Soot and grime pool low on every chunk.
	float low = smoothstep(1.6, 0.0, wpos.y) * 0.45;
	alb *= 1.0 - low * 0.6;
	// Dust settles on upward faces (pale grit), less on the charred chunks.
	float up = smoothstep(0.55, 0.95, n.y) * smoothstep(0.35, 0.75, fbm(wpos.xz * 0.9 + inst * 9.0));
	vec3 dust = desaturate(texture(dust_alb, wpos.xz * 0.35).rgb, 0.5) * vec3(0.95, 0.9, 0.84);
	alb = mix(alb, dust, up * 0.55 * (1.0 - charred * 0.6));

	NORMAL = normalize((VIEW_MATRIX * vec4(nw, 0.0)).xyz);
	ALBEDO = alb;
	AO = arm.r;
	AO_LIGHT_AFFECT = 0.5;
	ROUGHNESS = clamp(arm.g + charred * 0.05, 0.4, 1.0);
	SPECULAR = 0.4;
}
