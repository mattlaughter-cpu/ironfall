shader_type spatial;
// Procedural Victorian facades for primitive meshes (landmarks and skyline):
//   kind 0 = soot-stained brick, 1 = cream stucco with timber framing, 2 = slate roof,
//   3 = dressed stone trim. Walls get rows of arched windows, a random share of them gaslit.

#include "res://shaders/noise.gdshaderinc"
#include "res://shaders/pbr.gdshaderinc"

uniform int kind = 0;
uniform float windows = 1.0;        // 0 = blank wall
uniform float lit_share = 0.45;
uniform float soot = 0.4;
uniform float floor_h = 3.4;
uniform float win_spacing = 2.6;
uniform vec3 tint : source_color = vec3(1.0);
uniform sampler2D brk_alb : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D brk_nor : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D brk_arm : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D det_alb : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D det_nor : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D roof_alb : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D roof_nor : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D roof_arm : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D stn_alb : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D stn_nor : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D stn_arm : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;

global uniform vec2 cutaway_screen;
global uniform float cutaway_depth;
global uniform float cutaway_radius;

varying vec3 wpos;
varying vec3 wn;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	// Same see-through cutaway as the ruins so tall landmarks never hide the player's mech.
	if (cutaway_radius > 0.0 && wpos.y > 1.6 && -VERTEX.z < cutaway_depth - 3.0) {
		vec2 asp = vec2(VIEWPORT_SIZE.x / VIEWPORT_SIZE.y, 1.0);
		float dd = length((SCREEN_UV - cutaway_screen) * asp);
		float k = 1.0 - smoothstep(cutaway_radius * 0.75, cutaway_radius, dd);
		float dither = fract(dot(FRAGCOORD.xy, vec2(0.5, 0.25)) + fract(FRAGCOORD.y * 0.5) * 0.5);
		if (k * 0.92 > dither) {
			discard;
		}
	}
	bool wall = abs(wn.y) < 0.5;
	vec2 q = !wall ? wpos.xz : (abs(wn.x) > abs(wn.z) ? wpos.zy : wpos.xy);
	vec3 c;
	float rough = 0.85;
	float lit = 0.0;
	vec2 tuv = (wall ? q : wpos.xz) / 2.2;
	vec3 tn = texture(det_nor, tuv).rgb * 2.0 - 1.0;
	tn = normalize(vec3(tn.xy * 0.6, tn.z));
	float det_l = dot(texture(det_alb, tuv).rgb, vec3(0.33));
	float ao = 1.0;
	bool flat_n = false;
	if (kind == 2 || !wall && kind != 3) {
		// Clay tile roofs (terracotta on most buildings, weathered slate on some).
		float pick = hash12(floor(NODE_POSITION_WORLD.xz * 0.37) + 4.1);
		tuv = roof_uv(wpos, normalize(wn), 3.6);
		c = roof_tiles(roof_alb, roof_nor, roof_arm, tuv, pick, wpos, tn, ao, rough);
	} else if (kind == 3) {
		// Dressed sandstone trim.
		vec2 suv = q / 2.6;
		c = texture(stn_alb, suv).rgb * vec3(0.95, 0.88, 0.78);
		tn = texture(stn_nor, suv).rgb * 2.0 - 1.0;
		ao = texture(stn_arm, suv).r;
		tuv = suv;
	} else {
		if (kind == 0) {
			vec2 bq = q * vec2(2.2, 4.6);
			bq.x += step(1.0, mod(floor(bq.y), 2.0)) * 0.5;
			vec2 bf = fract(bq);
			float mortar = 1.0 - smoothstep(0.0, 0.07, min(min(bf.x, 1.0 - bf.x) * 0.5, min(bf.y, 1.0 - bf.y)));
			c = texture(brk_alb, tuv).rgb;
			c = mix(c, desaturate(c, 0.5), 0.15) * vec3(1.0, 0.9, 0.82);
			tn = texture(brk_nor, tuv).rgb * 2.0 - 1.0;
			ao = texture(brk_arm, tuv).r;
		} else {
			c = mix(vec3(0.5, 0.42, 0.3), vec3(0.58, 0.49, 0.36), vnoise(q * 0.7)) * (0.75 + det_l * 0.5);
			// Timber framing: posts, rails and a diagonal brace per bay.
			vec2 bay = vec2(fract(q.x / (win_spacing * 2.0)), fract(q.y / floor_h));
			float beam = step(abs(bay.x - 0.5), 0.02) + step(bay.y, 0.05) + step(0.95, bay.y);
			float diag = step(abs((bay.x - 0.02) - bay.y * 0.4), 0.02) * step(bay.x, 0.45);
			c = mix(c, vec3(0.16, 0.1, 0.06), clamp(beam + diag, 0.0, 1.0));
		}
		// Windows.
		if (windows > 0.5 && wpos.y > 1.2) {
			vec2 cell = vec2(floor(q.x / win_spacing), floor(wpos.y / floor_h));
			vec2 f = vec2(fract(q.x / win_spacing), fract(wpos.y / floor_h));
			vec2 wcen = vec2(0.5, 0.45);
			vec2 d = (f - wcen) * vec2(win_spacing, floor_h);
			float half_w = 0.48;
			float half_h = 0.95;
			float arch = d.y > half_h - half_w ? length(vec2(d.x, d.y - (half_h - half_w))) - half_w : max(abs(d.x) - half_w, -d.y - half_h);
			float frame = smoothstep(0.12, 0.0, abs(arch + 0.04)) * step(arch, 0.12);
			if (arch < 0.0) {
				float on = step(1.0 - lit_share, hash12(cell + floor(wpos.xz * 0.05) * 13.1));
				float mull = step(abs(d.x), 0.04) + step(abs(d.y - 0.1), 0.04);
				vec3 pane = mix(vec3(0.04, 0.04, 0.05), vec3(0.95, 0.66, 0.3), on);
				c = mix(pane, vec3(0.12, 0.08, 0.05), clamp(mull, 0.0, 1.0));
				lit = on * (1.0 - clamp(mull, 0.0, 1.0)) * (0.75 + 0.25 * vnoise(cell * 3.7));
				rough = 0.2;
				flat_n = true;
				ao = 1.0;
			}
			c = mix(c, vec3(0.6, 0.54, 0.44), frame * 0.8);
		}
		// Cornice line every floor.
		float cor = smoothstep(0.06, 0.0, abs(fract(wpos.y / floor_h) - 0.02));
		c = mix(c, vec3(0.5, 0.45, 0.38), cor * 0.6);
	}
	// Coal soot creeping down from the top and up from the street.
	float s = smoothstep(0.4, 0.9, fbm(q * 0.3 + wpos.xz * 0.05)) * soot;
	c = mix(c, vec3(0.06, 0.05, 0.045), s * 0.7 * (1.0 - lit));
	if (!flat_n) {
		vec3 nw = perturb(normalize(wn), wpos, tuv, tn);
		NORMAL = normalize((VIEW_MATRIX * vec4(nw, 0.0)).xyz);
	}
	AO = ao;
	AO_LIGHT_AFFECT = 0.3;
	ALBEDO = c * tint;
	ROUGHNESS = rough;
	EMISSION = vec3(1.0, 0.62, 0.26) * lit * 2.4;
}
