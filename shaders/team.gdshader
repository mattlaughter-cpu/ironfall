shader_type spatial;
// Kenney toy models re-skinned as steampunk machinery: neutral parts become aged brass/iron,
// saturated accent colours become the owning team's glowing furnace colour.

#include "res://shaders/noise.gdshaderinc"
#include "res://shaders/pbr.gdshaderinc"

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap;
uniform vec3 team_color : source_color = vec3(0.25, 0.62, 1.0);
uniform float glow = 1.2;
uniform float grime = 0.5;
instance uniform float hit_flash = 0.0;
uniform sampler2D rust_alb : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rust_nor : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D plate_arm : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float detail_scale = 1.1;   // tiles per model unit (Kenney models are ~1 unit)

varying vec3 wpos;
varying vec3 lp;
varying vec3 ln;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	lp = VERTEX;
	ln = NORMAL;
}

void fragment() {
	vec3 c = texture(albedo_tex, UV).rgb;
	float mx = max(c.r, max(c.g, c.b));
	float mn = min(c.r, min(c.g, c.b));
	float sat = (mx - mn) / max(mx, 0.001);
	float accent = smoothstep(0.35, 0.6, sat);
	float lum = dot(c, vec3(0.299, 0.587, 0.114));
	// Light greys -> brass, dark greys -> blackened iron, mid -> copper.
	vec3 brass = vec3(0.78, 0.58, 0.28);
	vec3 copper = vec3(0.68, 0.36, 0.2);
	vec3 iron = vec3(0.14, 0.13, 0.12);
	vec3 metal = mix(iron, copper, smoothstep(0.18, 0.45, lum));
	metal = mix(metal, brass, smoothstep(0.5, 0.8, lum));
	// Noise in model space so the grime rides along with moving drones instead of swimming.
	float n = fbm(lp.xz * 2.0 + lp.y);
	metal = mix(metal, metal * vec3(0.45, 0.4, 0.35), smoothstep(0.45, 0.8, n) * grime);
	metal = mix(metal, vec3(0.22, 0.42, 0.36), smoothstep(0.7, 0.82, fbm(lp.xz * 3.0 + 9.0)) * 0.4);
	// Photographic rust and pitting (CC0), triplanar in model space.
	vec3 nn = normalize(ln);
	vec3 tw = tri_weights(nn, 4.0);
	vec3 tp = lp * detail_scale;
	vec3 rtex = tri_tex(rust_alb, tp, tw).rgb;
	float rarm = tri_tex(plate_arm, tp * 0.5, tw).g;
	float corrode = smoothstep(0.4, 0.85, n) * grime;
	metal = mix(metal, rtex * vec3(0.6, 0.47, 0.37), corrode * 0.6);
	metal *= 0.88 + (dot(rtex, vec3(0.33)) - 0.3) * 0.3;
	vec3 nl = normalize(mix(nn, tri_nrm(rust_nor, tp, nn, tw), 0.3 + corrode * 0.4));
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(mat3(MODEL_MATRIX) * nl), 0.0)).xyz);
	// Accent texels become deep team enamel with chipped paint showing iron underneath, rather
	// than a flat glowing pastel. Team readability comes from a fresnel rim and a soft glow.
	vec3 enamel = mix(team_color, vec3(dot(team_color, vec3(0.33))), 0.25) * (0.28 + mx * 0.22);
	float chip = smoothstep(0.62, 0.72, dot(rtex, vec3(0.33)) + n * 0.25) * 0.8;
	vec3 team = mix(enamel, vec3(0.16, 0.15, 0.14) * (0.8 + dot(rtex, vec3(0.33))), chip);
	ALBEDO = mix(metal, team, accent);
	METALLIC = mix(0.8, mix(0.15, 0.7, chip), accent);
	ROUGHNESS = mix(0.36 + n * 0.2 + corrode * 0.25 + (rarm - 0.5) * 0.25, 0.35, accent);
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	EMISSION = team_color * accent * glow * (0.22 + rim * 0.9) * (1.0 - chip) + vec3(1.0, 0.95, 0.9) * hit_flash * 0.8;
}
