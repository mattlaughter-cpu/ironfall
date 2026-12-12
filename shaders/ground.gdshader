shader_type spatial;
render_mode cull_back;
// City floor between roads: cracked concrete, dirt, rubble dust, scorch, base plazas, canal banks.

#include "res://shaders/noise.gdshaderinc"

uniform vec3 concrete : source_color = vec3(0.36, 0.36, 0.35);
uniform vec3 dirt : source_color = vec3(0.24, 0.21, 0.18);
uniform vec3 ash : source_color = vec3(0.12, 0.115, 0.11);
uniform vec3 blue_team : source_color = vec3(0.25, 0.62, 1.0);
uniform vec3 red_team : source_color = vec3(1.0, 0.28, 0.22);
uniform float base_dist = 92.0;
uniform float base_radius = 26.0;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = wpos.xz;
	// Slabs: a broken, uneven grid of concrete paving (offset rows, missing slabs).
	vec2 slab = p / vec2(2.6, 1.9);
	slab.x += step(1.0, mod(floor(slab.y), 2.0)) * 0.5;
	vec2 sf = fract(slab);
	vec2 sid = floor(slab);
	float seams = 1.0 - smoothstep(0.0, 0.035, min(min(sf.x, 1.0 - sf.x), min(sf.y, 1.0 - sf.y)));
	float slab_tone = hash12(sid) * 0.22 - 0.11;
	vec3 c = concrete * (1.0 + slab_tone);
	float missing = step(0.93, hash12(sid + 3.1));

	// Dirt, mud and dust patches over the paving.
	float dirt_n = fbm(p * 0.06);
	float dirt_m = smoothstep(0.45, 0.68, dirt_n);
	c = mix(c, dirt * (0.8 + 0.4 * vnoise(p * 1.3)), max(dirt_m, missing * 0.9));

	// Scorch and ash blotches.
	float scorch = smoothstep(0.6, 0.8, fbm(p * 0.035 + 11.0));
	c = mix(c, ash, scorch * 0.8);

	// Fine rubble grit and stains.
	float grit = vnoise(p * 7.0) * vnoise(p * 15.0);
	c *= 0.82 + grit * 0.4;
	c *= 0.9 + 0.2 * fbm(p * 0.4 + 5.0);

	c = mix(c, c * 0.5, seams * (1.0 - dirt_m));
	c = mix(c, c * 0.4, cracks(p * 0.35) * (1.0 - dirt_m * 0.6));

	// Bases: dark industrial plating with team-coloured guide lines.
	float db = length(p - vec2(-base_dist, base_dist));
	float dr = length(p - vec2(base_dist, -base_dist));
	float in_b = 1.0 - smoothstep(base_radius - 2.0, base_radius + 2.0, db);
	float in_r = 1.0 - smoothstep(base_radius - 2.0, base_radius + 2.0, dr);
	vec2 hx = p / 3.0;
	vec2 hf = fract(hx);
	float plate_seam = 1.0 - smoothstep(0.0, 0.04, min(min(hf.x, 1.0 - hf.x), min(hf.y, 1.0 - hf.y)));
	vec3 plate = vec3(0.2, 0.205, 0.215) * (0.85 + hash12(floor(hx)) * 0.25);
	plate = mix(plate, plate * 0.5, plate_seam);
	float ring_b = smoothstep(0.12, 0.0, abs(db - base_radius + 3.0) - 0.15) + smoothstep(0.1, 0.0, abs(db - 14.0) - 0.1);
	float ring_r = smoothstep(0.12, 0.0, abs(dr - base_radius + 3.0) - 0.15) + smoothstep(0.1, 0.0, abs(dr - 14.0) - 0.1);
	c = mix(c, plate, max(in_b, in_r));
	vec3 glow = blue_team * ring_b * in_b + red_team * ring_r * in_r;

	ALBEDO = c;
	ROUGHNESS = 0.93;
	ALBEDO = mix(ALBEDO, ALBEDO * 0.5 + glow * 0.25, clamp(ring_b + ring_r, 0.0, 1.0) * 0.6);
	EMISSION = glow * 0.12;
}
