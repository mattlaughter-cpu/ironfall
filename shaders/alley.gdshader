shader_type spatial;
render_mode cull_disabled;
// Jungle back-alleys: old setts and cobbles, half buried in grit, broken at the edges so they
// bleed into the rubble instead of reading as a paved road.

#include "res://shaders/noise.gdshaderinc"

uniform float seed = 0.0;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = wpos.xz;
	float across = UV.x;
	// Ragged edges: discard toward the sides with noise so there is no straight border.
	float edge = abs(across - 0.5) * 2.0;
	float rag = fbm(p * 0.35 + seed) * 0.55 + vnoise(p * 1.7 + seed) * 0.25;
	if (edge > 0.35 + rag) {
		discard;
	}
	// Cobbles (irregular, worn).
	vec2 cq = p * vec2(1.9, 2.3);
	cq.x += step(1.0, mod(floor(cq.y), 2.0)) * 0.5;
	vec2 cf = fract(cq);
	float jit = hash12(floor(cq) + seed);
	float gap = 1.0 - smoothstep(0.0, 0.16 + jit * 0.05, min(min(cf.x, 1.0 - cf.x), min(cf.y, 1.0 - cf.y)));
	vec3 stone = mix(vec3(0.3, 0.27, 0.23), vec3(0.42, 0.36, 0.29), jit) * (0.8 + 0.3 * vnoise(p * 6.0));
	vec3 c = mix(stone, vec3(0.08, 0.07, 0.06), gap * 0.85);
	// Grit and rubble drifted over the stones, heavier at the edges.
	float grit = smoothstep(0.45, 0.75, fbm(p * 0.5 + seed * 2.0) + edge * 0.35);
	vec3 dirt = mix(vec3(0.2, 0.17, 0.13), vec3(0.28, 0.24, 0.19), vnoise(p * 3.0));
	c = mix(c, dirt, grit);
	// Missing setts.
	float hole = step(0.93, hash12(floor(cq) * 1.7 + seed)) * (1.0 - grit);
	c = mix(c, vec3(0.06, 0.05, 0.045), hole);
	// Puddles catching the lamplight.
	float puddle = smoothstep(0.72, 0.78, fbm(p * 0.22 + seed * 5.0)) * (1.0 - edge);
	c = mix(c, c * 0.35, puddle);
	ALBEDO = c;
	ROUGHNESS = mix(mix(0.8, 0.95, grit), 0.08, puddle);
	SPECULAR = mix(0.4, 0.9, puddle);
}
