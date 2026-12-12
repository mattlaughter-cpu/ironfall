shader_type spatial;
// Kenney toy models re-skinned as steampunk machinery: neutral parts become aged brass/iron,
// saturated accent colours become the owning team's glowing furnace colour.

#include "res://shaders/noise.gdshaderinc"

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap;
uniform vec3 team_color : source_color = vec3(0.25, 0.62, 1.0);
uniform float glow = 1.2;
uniform float grime = 0.5;
instance uniform float hit_flash = 0.0;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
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
	float n = fbm(wpos.xz * 2.0 + wpos.y);
	metal = mix(metal, metal * vec3(0.45, 0.4, 0.35), smoothstep(0.45, 0.8, n) * grime);
	metal = mix(metal, vec3(0.22, 0.42, 0.36), smoothstep(0.7, 0.82, fbm(wpos.xz * 3.0 + 9.0)) * 0.4);
	vec3 team = team_color * (0.45 + mx * 0.6);
	ALBEDO = mix(metal, team, accent);
	METALLIC = mix(0.8, 0.2, accent);
	ROUGHNESS = mix(0.4 + n * 0.25, 0.35, accent);
	EMISSION = team_color * accent * glow + vec3(1.0, 0.95, 0.9) * hit_flash * 0.8;
}
