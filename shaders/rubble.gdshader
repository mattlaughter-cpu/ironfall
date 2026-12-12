shader_type spatial;
// Collapsed floors / rubble heaps: broken concrete chunks faked with voronoi cells, dust and rebar.

#include "res://shaders/noise.gdshaderinc"

uniform vec3 tint : source_color = vec3(0.31, 0.3, 0.28);

varying vec3 wpos;
varying vec3 wn;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec2 p = abs(wn.y) > 0.5 ? wpos.xz : (abs(wn.x) > 0.5 ? wpos.zy : wpos.xy);
	vec2 v = voronoi(p * 2.2);
	vec2 v2 = voronoi(p * 5.5 + 3.0);
	float cell = hash12(floor(p * 2.2 + v.x * 0.5));
	float edge = 1.0 - smoothstep(0.0, 0.07, v.y);
	float edge2 = 1.0 - smoothstep(0.0, 0.05, v2.y);
	vec3 c = tint * (0.75 + cell * 0.45);
	// Mixed debris colours: brick, old paint, soot.
	float brick = smoothstep(0.82, 0.88, hash12(floor(p * 2.2) + 7.0));
	c = mix(c, vec3(0.3, 0.19, 0.15), brick * 0.5);
	c = mix(c, c * 0.45, edge * 0.7);
	c = mix(c, c * 0.7, edge2 * 0.5);
	c = mix(c, vec3(0.12, 0.11, 0.1), smoothstep(0.6, 0.82, fbm(p * 0.25)) * 0.6);
	// Dust settling on top faces.
	c = mix(c, vec3(0.42, 0.39, 0.35), clamp(wn.y, 0.0, 1.0) * 0.25 * fbm(p * 0.8));
	float rebar = step(0.99, vnoise(p * 9.0));
	c = mix(c, vec3(0.28, 0.12, 0.05), rebar);
	ALBEDO = c;
	ROUGHNESS = 1.0;
	AO = 1.0 - edge * 0.6;
	AO_LIGHT_AFFECT = 0.4;
}
