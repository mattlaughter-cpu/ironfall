shader_type spatial;
render_mode cull_back;
// Old Victorian carriage road: worn cobbles (photographic PBR set) between granite kerbs with
// cast-iron gutter grates, brass-capped tram rails, gear-cast iron manhole covers, mud washed onto
// the shoulders, shell scorch and rain puddles that settle into the joints first.
// UV.x runs across the road (0..1), UV.y along it in metres.

#include "res://shaders/noise.gdshaderinc"
#include "res://shaders/pbr.gdshaderinc"

uniform sampler2D sett_alb : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D sett_nor : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D sett_arm : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D mud_alb : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D mud_nor : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D mud_arm : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float road_width = 11.0;
uniform float road_length = 80.0;
uniform float seed = 0.0;
uniform float sett_scale = 2.6;   // metres per texture tile
uniform vec3 sett_tint : source_color = vec3(0.52, 0.42, 0.34);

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
	// At T-junctions two strips overlap. Blend cobbles to world-space so both planes match,
	// and fade strip-aligned details (rails, kerbs) so they don't T-bone.
	float end_d = min(along, max(road_length - along, 0.0));
	float jn = 1.0 - smoothstep(2.8, 6.5, end_d);
	vec2 wuv = p / sett_scale;
	float wm = tile_mask(wuv);
	vec3 walb = tex_var(sett_alb, wuv, wm).rgb * sett_tint;
	vec3 warm = tex_var(sett_arm, wuv, wm).rgb;
	vec3 wtn = nrm_var(sett_nor, wuv, wm);
	alb = mix(alb, walb, jn);
	arm = mix(arm, warm, jn);
	tn = normalize(mix(tn, wtn, jn));
	// Large-scale tone drift so long straights don't read as one repeated photo.
	float macro = fbm(p * 0.045);
	alb *= 0.72 + macro * 0.32;
	alb = mix(alb, alb * vec3(1.08, 0.92, 0.78), 0.22);

	// Mud and grit washed onto the shoulders and into patches.
	float shoulder = smoothstep(0.16, 0.0, min(across, 1.0 - across));
	float mud_n = fbm(p * 0.09 + seed * 2.0);
	float mud = clamp(smoothstep(0.62, 0.78, mud_n) + shoulder * smoothstep(0.35, 0.7, fbm(p * 0.35)), 0.0, 0.65);
	// Mud fills the joints before it covers the stones (low AO = joint).
	mud = smoothstep(0.0, 1.0, clamp(mud * 1.4 - arm.r * 0.5 + 0.1, 0.0, 1.0));
	vec2 muv = p / 3.2;
	vec3 malb = texture(mud_alb, muv).rgb * vec3(0.72, 0.66, 0.6);
	vec3 marm = texture(mud_arm, muv).rgb;
	vec3 mtn = texture(mud_nor, muv).rgb * 2.0 - 1.0;
	alb = mix(alb, malb, mud);
	arm = mix(arm, marm, mud);
	tn = normalize(mix(tn, mtn, mud));

	// Brass-capped tram rails: dark groove, worn iron head, sleepers between. Fade at junctions.
	float rail = 0.0;
	float groove = 0.0;
	for (int i = 0; i < 2; i++) {
		float x = 0.5 + (float(i) - 0.5) * 0.13;
		rail = max(rail, smoothstep(0.011, 0.005, abs(across - x)));
		groove = max(groove, smoothstep(0.018, 0.011, abs(across - x)) * (1.0 - smoothstep(0.011, 0.005, abs(across - x))));
	}
	float rail_break = step(0.12, vnoise(vec2(along * 0.07, floor(along * 0.04))));
	float rail_fade = (1.0 - jn) * rail_break * (1.0 - mud * 0.55);
	rail *= rail_fade;
	groove *= rail_fade;
	// Sleepers / chairs between the two rails.
	float between = step(abs(across - 0.5), 0.072) * (1.0 - rail);
	float sleeper = between * step(0.62, fract(along / 0.78)) * rail_fade;
	alb = mix(alb, vec3(0.04, 0.035, 0.03), groove * 0.95);
	vec3 steel = vec3(0.22, 0.20, 0.18) * (0.75 + 0.4 * vnoise(vec2(along * 2.4, across * 80.0)));
	float polish = smoothstep(0.004, 0.0, abs(across - 0.5 - 0.065)) + smoothstep(0.004, 0.0, abs(across - 0.5 + 0.065));
	steel = mix(steel, vec3(0.34, 0.31, 0.27), polish * 0.35);
	alb = mix(alb, steel, rail);
	alb = mix(alb, vec3(0.16, 0.11, 0.08) * (0.7 + 0.4 * vnoise(rp * 3.0)), sleeper * 0.85);
	tn = flatten_n(tn, max(max(rail, groove), sleeper * 0.5));

	// --- Granite kerbs and gutters along both edges.
	float metal = rail * 0.85;
	float rough_over = -1.0;
	float edge_m = min(across, 1.0 - across) * road_width;      // metres from the nearer edge
	float kerb = (1.0 - smoothstep(0.42, 0.46, edge_m)) * (1.0 - jn);
	float gutter = smoothstep(0.42, 0.46, edge_m) * (1.0 - smoothstep(0.78, 0.82, edge_m)) * (1.0 - jn);
	if (kerb > 0.0) {
		// Long dressed granite blocks with a chamfered top edge.
		float kb = along / 1.1 + seed * 7.0;
		float kj = smoothstep(0.03, 0.0, min(fract(kb), 1.0 - fract(kb)));
		vec3 granite = vec3(0.5, 0.48, 0.45) * (0.8 + 0.3 * hash12(vec2(floor(kb), seed))) * (0.85 + 0.3 * vnoise(rp * 6.0));
		granite *= 1.0 - kj * 0.6;
		float chamfer = smoothstep(0.3, 0.42, edge_m);
		alb = mix(alb, granite * (1.0 - chamfer * 0.35), kerb);
		tn = normalize(mix(tn, vec3(0.0, chamfer * 0.5 * sign(0.5 - across), 1.0), kerb));
		mud *= 1.0 - kerb;
	}
	// Gutter: a dark channel with a cast-iron drain grate every ~15 m.
	float gcell = floor((along + seed * 11.0) / 15.0);
	float gpos = fract((along + seed * 11.0) / 15.0) * 15.0 - 7.5;
	float grate = gutter * (1.0 - smoothstep(0.42, 0.46, abs(gpos)));
	alb = mix(alb, alb * 0.55, gutter * 0.6);
	if (grate > 0.0) {
		float slots = step(0.5, fract(gpos * 6.5));
		float frame = 1.0 - step(abs(gpos), 0.38) * step(0.5, edge_m) * step(edge_m, 0.74);
		vec3 iron = vec3(0.09, 0.085, 0.08) * (0.8 + 0.4 * vnoise(rp * 9.0));
		iron = mix(iron, vec3(0.28, 0.13, 0.05), smoothstep(0.55, 0.8, vnoise(rp * 4.0 + 3.0)) * 0.6);
		vec3 hole = vec3(0.01);
		alb = mix(alb, mix(iron, hole, slots * (1.0 - frame)), grate);
		tn = flatten_n(tn, grate);
		metal = max(metal, grate * 0.6 * (1.0 - slots * (1.0 - frame)));
		mud *= 1.0 - grate;
	}

	// --- Gear-cast iron manhole covers, one every ~26 m, off the rails.
	float mcell = floor((along + seed * 5.0) / 26.0);
	float mh = hash12(vec2(mcell, seed + 3.0));
	vec2 mc = vec2((mh > 0.5 ? 0.27 : 0.73) * road_width, (mcell + 0.5) * 26.0 - seed * 5.0 + (mh - 0.5) * 8.0);
	vec2 md = vec2(across * road_width, along) - mc;
	float mr = length(md);
	if (mr < 0.75 && mh > 0.12 && jn < 0.4) {
		float ang = atan(md.y, md.x);
		float teeth = 0.62 + 0.06 * step(0.0, sin(ang * 14.0));                      // toothed rim
		float cover = 1.0 - smoothstep(teeth - 0.015, teeth + 0.015, mr);
		float ring = smoothstep(0.03, 0.0, abs(mr - 0.44)) + smoothstep(0.025, 0.0, abs(mr - 0.2));
		float spokes = smoothstep(0.035, 0.0, abs(sin(ang * 3.0)) * mr) * step(0.2, mr) * step(mr, 0.44);
		float hub = 1.0 - smoothstep(0.08, 0.1, mr);
		float raised = clamp(ring + spokes + hub, 0.0, 1.0);
		float brass = step(0.75, mh);   // a few are brass-rimmed
		vec3 ironc = vec3(0.1, 0.095, 0.09) * (0.75 + 0.35 * vnoise(md * 14.0));
		ironc = mix(ironc, vec3(0.3, 0.14, 0.05), smoothstep(0.5, 0.85, vnoise(md * 5.0 + mh * 9.0)) * 0.55);
		vec3 relief = mix(ironc * 1.6, vec3(0.62, 0.46, 0.22), brass);
		vec3 mcol = mix(ironc, relief, raised);
		alb = mix(alb, mcol, cover);
		// Bevelled relief: tilt the normal across ring edges.
		vec2 g = normalize(md + 1e-4);
		tn = normalize(mix(tn, vec3(g * (raised - 0.5) * 0.25, 1.0), cover));
		metal = max(metal, cover * mix(0.55, 0.9, raised * brass));
		rough_over = mix(rough_over, mix(0.55, 0.3, raised), cover);
		mud *= 1.0 - cover;
	}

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
	float damp = smoothstep(0.42, 0.58, wet_n + joints * 0.25) * (1.0 - shoulder * 0.35);
	float pool = smoothstep(0.58, 0.70, wet_n + crater * 0.15);
	alb *= mix(1.0, 0.55, damp);
	alb *= mix(1.0, 0.58, pool);
	alb = mix(alb, alb * vec3(1.12, 0.85, 0.58), pool * 0.4);
	tn = flatten_n(tn, pool + damp * 0.2);
	float gloss = pool * pool * 0.85;

	vec3 nw = perturb(vec3(0.0, 1.0, 0.0), wpos, suv, tn);
	NORMAL = normalize((VIEW_MATRIX * vec4(nw, 0.0)).xyz);
	ALBEDO = alb;
	AO = arm.r;
	AO_LIGHT_AFFECT = 0.35;
	float r = mix(mix(arm.g, 0.92, scorch * 0.5) - damp * 0.12, 0.26, gloss) - rail * 0.45;
	if (rough_over >= 0.0) {
		r = rough_over;
	}
	ROUGHNESS = clamp(r, 0.04, 1.0);
	METALLIC = metal;
	SPECULAR = mix(0.45, 0.5, gloss);
}
