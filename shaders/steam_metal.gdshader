shader_type spatial;
// Aged steampunk metal: brass / copper / iron. Photographic detail (CC0) mapped triplanar in the
// mesh's own space so it sticks to moving mech parts: riveted plate normals and scratches on the
// clean metal, coarse rust and grime in the lows, verdigris blotches on copper and brass.

#include "res://shaders/noise.gdshaderinc"
#include "res://shaders/pbr.gdshaderinc"

uniform vec3 base_color : source_color = vec3(0.78, 0.58, 0.28);
uniform float metallic = 0.85;
uniform float roughness = 0.38;
uniform float patina = 0.35;       // verdigris amount (copper/brass)
uniform float grime = 0.5;
uniform float rivets = 0.0;        // rivet rows along UV seams
uniform vec3 emission_color : source_color = vec3(0.0);
uniform float emission_energy = 0.0;
uniform sampler2D plate_alb : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D plate_nor : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D plate_arm : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rust_alb : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rust_nor : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float detail_scale = 0.9;  // texture tiles per metre (mesh space)
uniform float detail_strength = 0.8;
uniform float paint = 0.0;         // 1 = enamel-painted steel (chips to bare metal)

varying vec3 wpos;
varying vec3 lp;
varying vec3 ln;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	lp = VERTEX;
	ln = NORMAL;
}

void fragment() {
	vec3 n = normalize(ln);
	vec3 w = tri_weights(n, 4.0);
	vec3 tp = lp * detail_scale + vec3(0.31, 0.17, 0.53);
	vec2 q = abs(n.y) > 0.6 ? lp.xz : (abs(n.x) > 0.6 ? lp.zy : lp.xy);

	// Clean metal: plate texture gives scratches, dents and roughness breakup.
	vec3 plate = tri_tex(plate_alb, tp, w).rgb;
	vec3 parm = tri_tex(plate_arm, tp, w).rgb;
	float plate_l = dot(plate, vec3(0.33));
	float hammer = vnoise(q * 9.0) * 0.5 + vnoise(q * 23.0) * 0.5;
	vec3 c = base_color * (0.86 + (plate_l - 0.45) * 0.3 * detail_strength + hammer * 0.12);

	// Grime and coarse rust pool low and in noise blotches (world height so parts near the
	// street get dirtier).
	float g = smoothstep(0.45, 0.85, fbm(q * 0.9 + 3.0)) * grime;
	g += smoothstep(1.5, 0.0, wpos.y) * grime * 0.35;
	g = clamp(g, 0.0, 0.85);
	vec3 rust = tri_tex(rust_alb, tp * 1.3, w).rgb;
	vec3 dirt = mix(vec3(0.08, 0.065, 0.05), rust * vec3(0.55, 0.42, 0.34), 0.6);
	c = mix(c, dirt, g);

	// Verdigris.
	float pat = smoothstep(0.58, 0.75, fbm(q * 1.4 + 11.0)) * patina;
	c = mix(c, vec3(0.22, 0.42, 0.36) * (0.8 + plate_l * 0.4), pat);

	// Enamel paint: chips and scuffs back to dark steel where the rust photo is bright, more on
	// convex-ish noise peaks; scratches from the plate roughness map.
	float chip = 0.0;
	if (paint > 0.0) {
		float rl = dot(rust, vec3(0.33));
		chip = smoothstep(0.5, 0.62, rl + (fbm(q * 3.0 + 5.0) - 0.5) * 0.5) * paint;
		chip = max(chip, smoothstep(0.78, 0.9, parm.g) * paint * 0.6);
		vec3 bare = vec3(0.32, 0.31, 0.3) * (0.7 + plate_l * 0.6);
		c = mix(c, bare, chip);
		// Paint darkens a little in the grime and gets a soft sheen variation.
		c *= 0.9 + 0.1 * hammer;
	}

	// Rivets.
	float rv = 0.0;
	if (rivets > 0.0) {
		vec2 cell = fract(UV * vec2(24.0, 6.0));
		rv = (1.0 - smoothstep(0.08, 0.16, length(cell - vec2(0.5, cell.y < 0.5 ? 0.11 : 0.89)))) * rivets;
		c = mix(c, base_color * 1.25, rv * 0.7);
	}

	// Normals: plate detail on clean metal, rust grain where it's dirty.
	// Fine grain only: the riveted plate's panel seams don't line up with primitive parts.
	vec3 n_rust = tri_nrm(rust_nor, tp * 1.3, n, w);
	vec3 nl = normalize(mix(n, n_rust, detail_strength * (0.3 + g * 0.6)));
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(mat3(MODEL_MATRIX) * nl), 0.0)).xyz);

	ALBEDO = c;
	float met = mix(metallic, 0.1, clamp(pat + g * 0.7, 0.0, 1.0));
	met = mix(met, mix(0.15, 0.8, chip), paint);
	METALLIC = met;
	float rgh = clamp(roughness + (parm.g - 0.5) * 0.35 * detail_strength + hammer * 0.12 + pat * 0.4 + g * 0.4 - rv * 0.2, 0.05, 1.0);
	ROUGHNESS = mix(rgh, mix(0.42 + g * 0.3, 0.55, chip), paint);
	AO = mix(1.0, parm.r, 0.6);
	AO_LIGHT_AFFECT = 0.25;
	EMISSION = emission_color * emission_energy;
}
