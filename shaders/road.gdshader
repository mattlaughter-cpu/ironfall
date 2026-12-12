shader_type spatial;
render_mode cull_back;
// Old asphalt road. UV.x runs across the road (0..1), UV.y along it in world units.
// Faded lane markings, cracks, potholes, patches and tyre-black scorch.

#include "res://shaders/noise.gdshaderinc"

uniform vec3 asphalt : source_color = vec3(0.13, 0.13, 0.135);
uniform vec3 paint_yellow : source_color = vec3(0.85, 0.66, 0.2);
uniform vec3 paint_white : source_color = vec3(0.82, 0.8, 0.76);
uniform float road_width = 11.0;
uniform float seed = 0.0;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = wpos.xz;
	float across = UV.x;                 // 0..1
	float along = UV.y;                  // metres
	vec3 c = asphalt * (0.85 + 0.3 * fbm(p * 0.35 + seed));
	// Aggregate speckle.
	c *= 0.9 + 0.2 * vnoise(p * 9.0);

	// Repair patches.
	float patch_n = fbm(p * 0.07 + seed * 2.0);
	float patch = smoothstep(0.6, 0.62, patch_n);
	c = mix(c, asphalt * 1.35, patch * 0.8);

	// Faded edge lines.
	float wear = smoothstep(0.25, 0.75, fbm(p * 0.25 + 3.0 + seed));
	float edge = smoothstep(0.012, 0.0, abs(across - 0.07)) + smoothstep(0.012, 0.0, abs(across - 0.93));
	c = mix(c, paint_white, edge * (1.0 - wear) * 0.55);

	// Old cobblestones showing through where the asphalt has worn away.
	float erode = smoothstep(0.63, 0.67, fbm(p * 0.07 + seed * 1.7 + 40.0));
	vec2 cob = p * vec2(1.6, 2.4);
	cob.x += step(1.0, mod(floor(cob.y), 2.0)) * 0.5;
	vec2 cf = fract(cob);
	float cobble_edge = 1.0 - smoothstep(0.0, 0.12, min(min(cf.x, 1.0 - cf.x), min(cf.y, 1.0 - cf.y)));
	vec3 stone = mix(vec3(0.33, 0.3, 0.27), vec3(0.42, 0.37, 0.32), hash12(floor(cob)));
	stone *= 0.8 + 0.3 * vnoise(p * 8.0);
	stone = mix(stone, vec3(0.06, 0.05, 0.045), cobble_edge * 0.85);
	c = mix(c, stone, erode);

	// Brass-capped tram rails down the middle of every old road.
	float rail = 0.0;
	for (int i = 0; i < 2; i++) {
		float x = 0.5 + (float(i) - 0.5) * 0.13;
		rail = max(rail, smoothstep(0.009, 0.004, abs(across - x)));
	}
	float groove = 0.0;
	for (int i = 0; i < 2; i++) {
		float x = 0.5 + (float(i) - 0.5) * 0.13 + 0.011;
		groove = max(groove, smoothstep(0.006, 0.002, abs(across - x)));
	}
	float rail_break = step(0.18, vnoise(vec2(along * 0.08, seed)));
	c = mix(c, vec3(0.02), groove * rail_break);
	c = mix(c, vec3(0.58, 0.5, 0.38), rail * rail_break);

	// Cracks (alligator + long).
	float cr = cracks(p * 0.45 + seed) * 0.8;
	vec2 vor = voronoi(p * 0.9);
	float alligator = (1.0 - smoothstep(0.0, 0.05, vor.y)) * smoothstep(0.55, 0.7, fbm(p * 0.05 + 7.0));
	c = mix(c, vec3(0.03), clamp(cr + alligator, 0.0, 1.0) * 0.85);

	// Potholes and shell craters: darker, wet-looking.
	float hole = smoothstep(0.72, 0.76, fbm(p * 0.11 + seed * 5.0));
	c = mix(c, vec3(0.05, 0.045, 0.04), hole);

	// Scorch from vehicle fires.
	float scorch = smoothstep(0.6, 0.85, fbm(p * 0.04 + 21.0 + seed));
	c = mix(c, vec3(0.03, 0.028, 0.026), scorch * 0.7);

	// Dirt washed onto the shoulders.
	float shoulder = smoothstep(0.12, 0.0, min(across, 1.0 - across));
	c = mix(c, vec3(0.27, 0.23, 0.19), shoulder * 0.6 * fbm(p * 0.3));

	ALBEDO = c;
	ROUGHNESS = mix(mix(0.86, 0.35, hole), 0.3, rail * rail_break);
	METALLIC = rail * rail_break * 0.8;
	SPECULAR = mix(0.4, 0.8, hole);
}
