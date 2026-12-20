shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;
// War-damaged buildings and props. Takes a Kenney colormap, grimes it, scorches it and cuts the
// top off along a jagged line so shelled buildings read as hollow ruins.

#include "res://shaders/noise.gdshaderinc"
#include "res://shaders/pbr.gdshaderinc"

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
// Photographic detail (CC0): brick for Victorian brickwork, broken concrete for everything else.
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
uniform float wear : hint_range(0.0, 1.0) = 0.6;       // desaturation + grime
uniform float soot : hint_range(0.0, 1.0) = 0.5;       // burn marks
uniform vec3 grime_color : source_color = vec3(0.23, 0.2, 0.17);
uniform vec3 ember_color : source_color = vec3(1.0, 0.38, 0.08);
instance uniform float cut_h = 1000.0;                  // world height of the break line
instance uniform float cut_jag = 2.0;                   // jaggedness of the break
instance uniform float burnt = 0.0;                     // 1 = charred wreck (cars)
instance uniform float seed = 0.0;
instance uniform float victorian = 0.0;              // 1 = remap to brick/stucco/slate/gaslit windows
instance uniform float aristocrat = 0.0;             // 0 industrial slum .. 1 grand quarter

global uniform vec2 cutaway_screen;
global uniform float cutaway_depth;
global uniform float cutaway_radius;

varying vec3 wpos;
varying vec3 wnorm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnorm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	// Jagged break line.
	float jag = fbm(wpos.xz * 0.35 + vec2(seed * 7.3, wpos.y * 0.05)) * cut_jag
		+ (vnoise(vec2(wpos.x + wpos.z, seed) * 1.7) - 0.5) * cut_jag * 0.8;
	float line = cut_h + jag;
	if (wpos.y > line) {
		discard;
	}
	// League-style cutaway: dissolve geometry between the camera and the player's mech.
	if (cutaway_radius > 0.0 && wpos.y > 1.6 && -VERTEX.z < cutaway_depth - 3.0) {
		vec2 asp = vec2(VIEWPORT_SIZE.x / VIEWPORT_SIZE.y, 1.0);
		float d = length((SCREEN_UV - cutaway_screen) * asp);
		float k = 1.0 - smoothstep(cutaway_radius * 0.75, cutaway_radius, d);
		float dither = fract(dot(FRAGCOORD.xy, vec2(0.5, 0.25)) + fract(FRAGCOORD.y * 0.5) * 0.5);
		if (k * 0.92 > dither) {
			discard;
		}
	}
	vec3 src = texture(albedo_tex, UV).rgb;
	vec3 base;
	bool up_face = wnorm.y > 0.6;
	vec2 duv = (up_face ? wpos.xz : (abs(wnorm.x) > abs(wnorm.z) ? wpos.zy : wpos.xy)) / 2.4;
	vec3 tn = texture(det_nor, duv).rgb * 2.0 - 1.0;
	tn = normalize(vec3(tn.xy * 0.7, tn.z));
	float det_l = dot(texture(det_alb, duv).rgb, vec3(0.33));
	float ao = 1.0;
	vec2 nuv = duv;          // the UV frame `tn` is expressed in (for perturb)
	float rgh = -1.0;        // < 0 = default roughness
	float lit_window = 0.0;
	float metal = 0.0;
	if (victorian > 0.5) {
		// Victorian remap of the Kenney palette (see colormap): glass -> gaslit or dark panes,
		// warm hues -> brick, whites -> cream stucco/stone, greys -> slate & ironwork,
		// other saturated hues -> muted Victorian paints (oxblood, bottle green, ochre).
		float mx = max(src.r, max(src.g, src.b));
		float mn = min(src.r, min(src.g, src.b));
		float sat = (mx - mn) / max(mx, 0.001);
		float lum = dot(src, vec3(0.299, 0.587, 0.114));
		bool glass = src.b > src.r + 0.08 && lum > 0.45 && sat < 0.5;
		bool warm = src.r > src.b + 0.12 && sat > 0.25;
		bool roof = wnorm.y > 0.6;
		vec2 wq = abs(wnorm.x) > abs(wnorm.z) ? wpos.zy : wpos.xy;
		// Brick bond in world space.
		vec2 bq = wq * vec2(2.2, 4.6);
		bq.x += step(1.0, mod(floor(bq.y), 2.0)) * 0.5;
		vec2 bf = fract(bq);
		float mortar = 1.0 - smoothstep(0.0, 0.07, min(min(bf.x, 1.0 - bf.x) * 0.5, min(bf.y, 1.0 - bf.y)));
		float bh = hash12(floor(bq) + seed);
		vec2 buv = wq / 2.1 + seed * 0.37;
		vec3 brick = texture(brk_alb, buv).rgb;
		brick = mix(brick, desaturate(brick, 0.5), 0.15) * vec3(1.0, 0.9, 0.82) * (0.85 + 0.25 * bh);
		vec3 stucco = mix(vec3(0.48, 0.4, 0.29), vec3(0.56, 0.47, 0.34), vnoise(wq * 0.8 + seed));
		vec2 suv = wq / 2.6 + seed * 0.21;
		vec3 stone = texture(stn_alb, suv).rgb * vec3(0.92, 0.86, 0.76);
		if (glass) {
			vec2 cell = floor(wq / vec2(2.2, 2.6));
			float on = step(0.62 - aristocrat * 0.2, hash12(cell + seed * 1.3));
			// Small-paned sash windows: iron glazing bars every ~0.55 m.
			vec2 pf = fract(wq * vec2(1.8, 1.4));
			float bar = 1.0 - step(0.12, min(min(pf.x, 1.0 - pf.x), min(pf.y, 1.0 - pf.y)));
			base = mix(vec3(0.05, 0.05, 0.06), vec3(0.42, 0.24, 0.1), on);
			base = mix(base, vec3(0.1, 0.07, 0.05), bar);
			lit_window = on * (1.0 - bar) * (0.6 + 0.4 * vnoise(wq * 3.0));
		} else if (roof && lum < 0.75) {
			// Clay tile roofs: terracotta on most, grey slate on some.
			nuv = roof_uv(wpos, normalize(wnorm), 3.6);
			base = roof_tiles(roof_alb, roof_nor, roof_arm, nuv, hash12(vec2(seed, 1.7)), wpos, tn, ao, rgh);
		} else if (roof) {
			// Pale flat roofs and parapet tops: dressed sandstone.
			nuv = wpos.xz / 2.6 + seed * 0.13;
			base = texture(stn_alb, nuv).rgb * vec3(0.9, 0.84, 0.75);
			tn = texture(stn_nor, nuv).rgb * 2.0 - 1.0;
		} else if (warm) {
			base = mix(brick, stucco * (0.75 + det_l * 0.5), aristocrat * 0.6);
			if (aristocrat < 0.5) {
				tn = texture(brk_nor, buv).rgb * 2.0 - 1.0;
				ao = texture(brk_arm, buv).r;
				nuv = buv;
			}
		} else if (lum > 0.82) {
			base = mix(stucco * 0.9, vec3(0.58, 0.5, 0.38), aristocrat);
		} else if (sat < 0.2) {
			base = lum > 0.45 ? stone : vec3(0.1, 0.095, 0.09);
			if (lum > 0.45) {
				tn = texture(stn_nor, suv).rgb * 2.0 - 1.0;
				nuv = suv;
			}
			metal = lum > 0.45 ? 0.0 : 0.5;
		} else {
			float hsel = fract((src.g - src.b) * 3.0 + src.r * 1.7);
			vec3 paint = hsel < 0.33 ? vec3(0.35, 0.1, 0.08) : (hsel < 0.66 ? vec3(0.1, 0.24, 0.17) : vec3(0.55, 0.4, 0.15));
			base = paint * (0.6 + lum * 0.6);
		}
		base *= 0.95;
	} else {
		base = desaturate(src, wear * 0.7);
		// Kenney whites are near 1.0: pull everything into a dusty concrete range.
		base = mix(base, base * vec3(0.62, 0.6, 0.57), wear);
		base = min(base, vec3(0.5));
		// Concrete grain from the photographic set so walls aren't flat colour.
		base *= 0.7 + det_l * 0.65;
	}

	// Grime streaks running down walls.
	float streak = vnoise(vec2(wpos.x * 2.1 + wpos.z * 1.3, wpos.y * 0.25 + seed));
	float grime = smoothstep(0.35, 0.85, fbm(wpos.xz * 0.6 + wpos.y * 0.15) * 0.7 + streak * 0.5);
	base = mix(base, grime_color, grime * wear * 0.55 * (1.0 - aristocrat * 0.6));

	// Scorch: blotches + darkening toward the break line.
	float scorch_n = fbm(wpos.xz * 0.22 + wpos.y * 0.31 + seed * 3.1);
	float near_break = 1.0 - smoothstep(0.0, 2.2, line - wpos.y);
	near_break *= 0.4 + 0.6 * vnoise(wpos.xz * 1.3 + wpos.y);
	float burn = clamp(smoothstep(0.55, 0.8, scorch_n) * soot + near_break * 0.7 * step(cut_h, 900.0), 0.0, 1.0);
	burn = max(burn, burnt);
	base = mix(base, vec3(0.06, 0.055, 0.05), burn * 0.85);

	// Rust on charred vehicles.
	float rust = smoothstep(0.5, 0.75, fbm(wpos.xz * 3.0 + seed));
	base = mix(base, vec3(0.32, 0.14, 0.06), rust * burnt * 0.6);

	// Inside faces of the shell are dark plaster.
	if (!FRONT_FACING) {
		base = vec3(0.2, 0.19, 0.18) * (0.6 + 0.4 * vnoise(wpos.xz * 2.0 + wpos.y)) * (0.7 + det_l * 0.6);
		NORMAL = -NORMAL;
	} else {
		vec3 nw = perturb(normalize(wnorm), wpos, nuv, tn);
		NORMAL = normalize((VIEW_MATRIX * vec4(nw, 0.0)).xyz);
	}
	AO = ao;
	AO_LIGHT_AFFECT = 0.3;
	ALBEDO = base;
	ROUGHNESS = mix(rgh >= 0.0 ? rgh : mix(0.82, 0.5, metal), 0.95, burn);
	METALLIC = metal;

	// Glowing embers right at the break.
	float ember_band = 1.0 - smoothstep(0.0, 0.18, line - wpos.y);
	float ember_n = smoothstep(0.72, 0.9, vnoise(wpos.xz * 2.4 + TIME * 0.15 + seed));
	EMISSION = ember_color * ember_band * ember_n * 1.6 * step(cut_h, 900.0) * soot * float(FRONT_FACING)
		+ vec3(1.0, 0.55, 0.2) * lit_window * (1.0 - burn) * 0.5 * float(FRONT_FACING);
}
