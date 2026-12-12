shader_type spatial;
// Aged steampunk metal: brass / copper / iron with hammered roughness, grime in the lows,
// verdigris patina blotches and soot. Works on primitive meshes via world-space noise.

#include "res://shaders/noise.gdshaderinc"

uniform vec3 base_color : source_color = vec3(0.78, 0.58, 0.28);
uniform float metallic = 0.85;
uniform float roughness = 0.38;
uniform float patina = 0.35;       // verdigris amount (copper/brass)
uniform float grime = 0.5;
uniform float rivets = 0.0;        // rivet rows along UV seams
uniform vec3 emission_color : source_color = vec3(0.0);
uniform float emission_energy = 0.0;

varying vec3 wpos;
varying vec3 wn;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 p = wpos;
	vec2 q = abs(wn.y) > 0.6 ? p.xz : (abs(wn.x) > 0.6 ? p.zy : p.xy);
	float hammer = vnoise(q * 9.0) * 0.5 + vnoise(q * 23.0) * 0.5;
	vec3 c = base_color * (0.85 + hammer * 0.25);
	// Grime pools low and in streaks.
	float g = smoothstep(0.45, 0.85, fbm(q * 0.9 + 3.0)) * grime;
	g += smoothstep(1.5, 0.0, p.y) * grime * 0.35;
	c = mix(c, vec3(0.08, 0.065, 0.05), clamp(g, 0.0, 0.85));
	// Verdigris.
	float pat = smoothstep(0.58, 0.75, fbm(q * 1.4 + 11.0)) * patina;
	c = mix(c, vec3(0.22, 0.42, 0.36), pat);
	// Rivets.
	float rv = 0.0;
	if (rivets > 0.0) {
		vec2 cell = fract(UV * vec2(24.0, 6.0));
		float edge = step(cell.y, 0.22) + step(0.78, cell.y);
		rv = (1.0 - smoothstep(0.08, 0.16, length(cell - vec2(0.5, cell.y < 0.5 ? 0.11 : 0.89)))) * rivets;
		c = mix(c, base_color * 1.25, rv * 0.7);
	}
	ALBEDO = c;
	METALLIC = mix(metallic, 0.1, pat + g * 0.5);
	ROUGHNESS = clamp(roughness + hammer * 0.18 + pat * 0.4 + g * 0.35 - rv * 0.2, 0.05, 1.0);
	EMISSION = emission_color * emission_energy;
}
