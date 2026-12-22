shader_type spatial;
render_mode cull_back;
// City floor between the roads: old brick paving (photographic PBR) torn up to broken concrete
// and mud where shells landed, with ash and scorch; the two base plazas are dressed sandstone
// flags around a riveted iron deck ring with a toothed gear rim and team-lit brass guide rings.

#include "res://shaders/noise.gdshaderinc"
#include "res://shaders/pbr.gdshaderinc"

uniform sampler2D con_alb : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D con_nor : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D con_arm : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D mud_alb : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D mud_nor : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D mud_arm : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D flag_alb : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D flag_nor : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D flag_arm : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D brk_alb : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D brk_nor : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D brk_arm : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D irn_alb : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D irn_nor : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D irn_arm : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 blue_team : source_color = vec3(0.25, 0.62, 1.0);
uniform vec3 red_team : source_color = vec3(1.0, 0.28, 0.22);
uniform float base_dist = 92.0;
uniform float base_radius = 26.0;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = wpos.xz;
	// Texture/noise coordinates folded through the map centre, so both team halves get the same
	// paving, mud and scorch (the seam runs along the canal). Base geometry still uses p.
	vec2 q = (p.y - p.x >= 0.0) ? p : -p;

	// --- Old brick paving, laid in courses that turn with each city block.
	float blk = hash12(floor(q / 24.0) + 2.0);
	vec2 cuv = rot2(q, step(0.5, blk) * 1.5707963) / 2.8;
	float m = tile_mask(cuv);
	vec3 alb = tex_var(brk_alb, cuv, m).rgb * vec3(0.82, 0.74, 0.68);
	vec3 arm = tex_var(brk_arm, cuv, m).rgb;
	vec3 tn = nrm_var(brk_nor, cuv, m);
	alb = mix(alb, desaturate(alb, 0.5), 0.2);
	alb *= 0.68 + 0.34 * fbm(q * 0.05);
	// Torn up to the concrete bed where shells landed.
	float torn = smoothstep(0.58, 0.66, fbm(q * 0.07 + 31.0));
	vec2 kuv = q / 3.4;
	float km = tile_mask(kuv + 5.0);
	vec3 kalb = desaturate(tex_var(con_alb, kuv, km).rgb, 0.35) * vec3(0.8, 0.79, 0.78);
	alb = mix(alb, kalb, torn);
	arm = mix(arm, tex_var(con_arm, kuv, km).rgb, torn);
	tn = normalize(mix(tn, nrm_var(con_nor, kuv, km), torn));

	// --- Mud and rubble dust in drifts.
	float mud = smoothstep(0.55, 0.72, fbm(q * 0.055));
	mud = clamp(mud * 1.2 - arm.r * 0.35, 0.0, 1.0);
	vec2 muv = q / 3.0;
	float mm2 = tile_mask(muv + 11.0);
	vec3 malb = tex_var(mud_alb, muv, mm2).rgb * vec3(0.7, 0.64, 0.58);
	alb = mix(alb, malb, mud);
	arm = mix(arm, tex_var(mud_arm, muv, mm2).rgb, mud);
	tn = normalize(mix(tn, nrm_var(mud_nor, muv, mm2), mud));

	// --- Scorch and ash blotches.
	float scorch = smoothstep(0.6, 0.82, fbm(q * 0.035 + 11.0));
	alb = mix(alb, alb * vec3(0.16, 0.15, 0.145), scorch * 0.8);

	// --- Bases: granite flagstones with team-coloured guide rings.
	float db = length(p - vec2(-base_dist, base_dist));
	float dr = length(p - vec2(base_dist, -base_dist));
	float in_b = 1.0 - smoothstep(base_radius - 2.0, base_radius + 2.0, db);
	float in_r = 1.0 - smoothstep(base_radius - 2.0, base_radius + 2.0, dr);
	float in_base = max(in_b, in_r);
	vec2 fuv = q / 4.2;
	float fm = tile_mask(fuv + 3.0);
	vec3 falb = tex_var(flag_alb, fuv, fm).rgb * vec3(0.78, 0.78, 0.8);
	vec3 farm = tex_var(flag_arm, fuv, fm).rgb;
	vec3 ftn = nrm_var(flag_nor, fuv, fm);
	falb = mix(falb, desaturate(falb, 0.4), 0.2) * vec3(1.02, 0.94, 0.84);
	// Soot creeping in from the edge of the plaza.
	falb *= 0.72 + 0.4 * fbm(q * 0.12 + 4.0) * smoothstep(base_radius, base_radius - 12.0, min(db, dr));
	// Riveted iron deck ring around the reactor, with a toothed gear rim.
	float dmin = min(db, dr);
	vec2 bc = db < dr ? vec2(-base_dist, base_dist) : vec2(base_dist, -base_dist);
	vec2 bd = p - bc;
	float ang = atan(bd.y, bd.x);
	float rim = 19.0 + 0.55 * smoothstep(-0.25, 0.25, sin(ang * 36.0));
	float deck = smoothstep(rim + 0.06, rim - 0.06, dmin) * smoothstep(5.8, 6.0, dmin);
	vec2 iuv = q / 2.6;
	vec3 ialb = texture(irn_alb, iuv).rgb * vec3(0.8, 0.74, 0.68);
	vec3 iarm = texture(irn_arm, iuv).rgb;
	vec3 itn = texture(irn_nor, iuv).rgb * 2.0 - 1.0;
	// Radial seams every 15 degrees with rivet rows.
	float seam_a = abs(fract(ang / 0.2617994) - 0.5) * 0.2617994 * dmin;
	float seam = smoothstep(0.07, 0.02, seam_a);
	float riv = step(seam_a, 0.16) * step(0.75, fract(dmin * 1.4)) * smoothstep(0.1, 0.03, abs(seam_a - 0.12));
	ialb = mix(ialb, vec3(0.03), seam * 0.8);
	ialb = mix(ialb, vec3(0.5, 0.38, 0.2), riv);
	falb = mix(falb, ialb, deck);
	farm = mix(farm, iarm, deck);
	ftn = normalize(mix(ftn, itn, deck));
	alb = mix(alb, falb, in_base);
	arm = mix(arm, farm, in_base);
	tn = normalize(mix(tn, ftn, in_base));
	float ring_b = smoothstep(0.12, 0.0, abs(db - base_radius + 3.0) - 0.15) + smoothstep(0.1, 0.0, abs(db - 14.0) - 0.1);
	float ring_r = smoothstep(0.12, 0.0, abs(dr - base_radius + 3.0) - 0.15) + smoothstep(0.1, 0.0, abs(dr - 14.0) - 0.1);
	ring_b *= in_b;
	ring_r *= in_r;
	float ring = clamp(ring_b + ring_r, 0.0, 1.0);
	vec3 glow = blue_team * ring_b + red_team * ring_r;
	// Brass inlay under the glow.
	alb = mix(alb, vec3(0.55, 0.42, 0.22), ring * 0.8);
	tn = flatten_n(tn, ring);

	// Puddles in the hollows.
	float wet = smoothstep(0.68, 0.76, fbm(q * 0.12 + 90.0) + (1.0 - arm.r) * 0.1) * (1.0 - scorch * 0.5);
	alb *= mix(1.0, 0.62, wet);
	tn = flatten_n(tn, wet);
	float gloss = wet * wet;

	vec3 nw = perturb(vec3(0.0, 1.0, 0.0), wpos, cuv, tn);
	NORMAL = normalize((VIEW_MATRIX * vec4(nw, 0.0)).xyz);
	ALBEDO = alb;
	AO = arm.r;
	AO_LIGHT_AFFECT = 0.3;
	ROUGHNESS = clamp(mix(mix(arm.g, 0.3, ring * 0.7), 0.42, gloss), 0.05, 1.0);
	METALLIC = max(ring * 0.7, deck * in_base * 0.65);
	SPECULAR = mix(0.45, 0.25, gloss);
	EMISSION = glow * 0.35;
}
