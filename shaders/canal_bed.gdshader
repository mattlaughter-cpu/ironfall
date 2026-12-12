shader_type spatial;
render_mode cull_back;
// Drained, shell-torn canal. The lock gates were blown and most of the water ran out: a bed of
// silt and mud (photographic PBR) that dries and cracks away from the channel, masonry and grit
// fallen from the embankment along the walls, and a narrow sluggish stream of murky, oily water
// winding down the middle, with brown scum where it laps the mud.
// Mesh UVs (map.gd _canal_strip): UV.x 0..1 bank to bank, UV.y metres along the centreline.

#include "res://shaders/noise.gdshaderinc"
#include "res://shaders/pbr.gdshaderinc"

uniform sampler2D mud_alb : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D mud_nor : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D mud_arm : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grit_alb : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grit_nor : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grit_arm : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float bed_width = 13.0;
uniform vec3 water_deep : source_color = vec3(0.2, 0.22, 0.12);
uniform vec3 water_silt : source_color = vec3(0.34, 0.3, 0.19);
uniform vec3 scum : source_color = vec3(0.36, 0.32, 0.24);
uniform float flow_speed = 0.45;

varying vec3 wpos;

float ripple_h(vec2 q, float t) {
	// q: x across, y along (metres).
	float h = sin(q.y * 2.1 - t * 2.4 + sin(q.x * 1.3 + t * 0.7) * 1.2) * 0.25;
	h += vnoise(q * vec2(2.2, 1.0) + vec2(0.0, -t * flow_speed * 2.0)) * 0.55;
	h += vnoise(q * vec2(5.0, 2.6) + vec2(t * 0.2, -t * flow_speed * 4.0)) * 0.2;
	return h;
}

// Centre and half-width of the trickle, in metres across the bed.
float stream_c(float along) {
	return sin(along * 0.083 + 1.3) * 1.9 + sin(along * 0.031 + 0.4) * 1.5 + (fbm(vec2(along * 0.04, 7.0)) - 0.5) * 2.2;
}

float stream_w(float along) {
	return 1.15 + 1.1 * fbm(vec2(along * 0.07, 3.0));
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float across = UV.x;
	float along = UV.y;
	vec2 q = vec2((across - 0.5) * bed_width, along);
	float t = TIME;

	float sc = stream_c(along);
	float sw = stream_w(along);
	float wob = (vnoise(q * vec2(1.4, 0.9)) - 0.5) * 0.6;
	float ds = abs(q.x - sc) + wob;
	float water = 1.0 - smoothstep(sw - 0.25, sw + 0.1, ds);
	float damp = 1.0 - smoothstep(sw, sw + 2.6, ds);          // wet mud beside the stream
	float dry = smoothstep(sw + 2.0, sw + 4.5, ds);           // cracked dry silt further out
	float edge = abs(across - 0.5) * 2.0;
	float wall = smoothstep(0.62, 0.92, edge + (fbm(q * 0.45) - 0.5) * 0.35);  // fallen grit

	// --- Mud bed.
	vec2 muv = wpos.xz / 2.8;
	float m = tile_mask(muv);
	vec3 alb = tex_var(mud_alb, muv, m).rgb * vec3(0.72, 0.66, 0.58);
	vec3 arm = tex_var(mud_arm, muv, m).rgb;
	vec3 tn = nrm_var(mud_nor, muv, m);
	// Dried silt: paler, greyer, broken into polygon cracks.
	vec2 v = voronoi(wpos.xz * 0.85);
	float crack = (1.0 - smoothstep(0.0, 0.06, v.y)) * dry;
	vec3 silt = desaturate(alb, 0.5) * vec3(1.4, 1.28, 1.08);
	alb = mix(alb, silt, dry * 0.75);
	alb = mix(alb, alb * 0.25, crack);
	tn = normalize(mix(tn, vec3(0.0, 0.0, 1.0), dry * 0.35));
	// Damp mud darkens and gets a soft sheen.
	alb *= mix(1.0, 0.7, damp);

	// --- Masonry grit and broken stone along the walls.
	vec2 guv = wpos.xz / 2.4;
	float gm = tile_mask(guv + 5.0);
	vec3 galb = desaturate(tex_var(grit_alb, guv, gm).rgb, 0.4) * vec3(0.8, 0.77, 0.74);
	alb = mix(alb, galb, wall * (1.0 - damp));
	arm = mix(arm, tex_var(grit_arm, guv, gm).rgb, wall);
	tn = normalize(mix(tn, nrm_var(grit_nor, guv, gm), wall * (1.0 - damp)));

	// --- The stream.
	float e = 0.1;
	vec2 sq = vec2(q.x - sc, along);
	float h0 = ripple_h(sq, t);
	float hx = ripple_h(sq + vec2(e, 0.0), t);
	float hz = ripple_h(sq + vec2(0.0, e), t);
	vec3 wtn = normalize(vec3((h0 - hx) * 0.35, (h0 - hz) * 0.35, 1.0));
	float depth = 1.0 - smoothstep(0.0, sw, ds);
	vec3 wc = mix(water_silt, water_deep, smoothstep(0.1, 0.8, depth));
	// Faint oily slick drifting on the surface (kept dark and nearly neutral).
	float slick = smoothstep(0.55, 0.8, fbm(vec2(sq.x * 0.6, along * 0.18 - t * flow_speed * 0.18)));
	wc = mix(wc, wc * vec3(0.8, 0.9, 1.05) + vec3(0.01, 0.0, 0.015), slick * 0.6);
	// Brown scum and froth where the water meets the mud, drifting with the current.
	float rim = smoothstep(0.55, 0.0, abs(ds - sw + 0.15));
	float froth = rim * smoothstep(0.35, 0.7, vnoise(vec2(sq.x * 3.0, along * 1.2 - t * flow_speed * 1.6)));
	wc = mix(wc, scum, froth * 0.7);

	alb = mix(alb, wc, water);
	tn = normalize(mix(tn, wtn, water));
	vec3 nw = perturb(vec3(0.0, 1.0, 0.0), wpos, q / 2.8, tn);
	NORMAL = normalize((VIEW_MATRIX * vec4(nw, 0.0)).xyz);
	ALBEDO = alb;
	AO = mix(arm.r, 1.0, water);
	AO_LIGHT_AFFECT = 0.3;
	float rough = mix(arm.g, 0.55, damp * 0.6);
	// Stagnant, silty water: a dull sheen, not a mirror, so it reads murky brown-green
	// rather than reflecting the sky as a blue-white streak.
	ROUGHNESS = mix(rough, mix(0.3, 0.7, froth), water);
	SPECULAR = mix(0.45, 0.3, water);
	// Murky water scatters a little light back up so it never reads as a black hole.
	EMISSION = wc * water * 0.25;
}
