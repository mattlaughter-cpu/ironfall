shader_type spatial;
render_mode cull_back;
// Victorian canal embankment: soot-stained red brick wall faces (stretcher bond, lime mortar,
// green waterline algae) or dressed granite coping / step blocks. World-space so it tiles
// seamlessly across many MultiMesh boxes. The canal runs along the +X+Z diagonal.

#include "res://shaders/noise.gdshaderinc"

uniform int mode = 0; // 0 = brick, 1 = granite
uniform vec3 brick_a : source_color = vec3(0.55, 0.27, 0.17);
uniform vec3 brick_b : source_color = vec3(0.42, 0.21, 0.15);
uniform vec3 mortar : source_color = vec3(0.62, 0.57, 0.48);
uniform vec3 granite : source_color = vec3(0.56, 0.54, 0.5);
uniform vec3 algae : source_color = vec3(0.2, 0.3, 0.18);

varying vec3 wpos;
varying vec3 wnrm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	float along = dot(wpos.xz, vec2(0.7071, 0.7071));
	float across = dot(wpos.xz, vec2(-0.7071, 0.7071));
	vec2 uv;
	if (abs(wnrm.y) > 0.6) {
		uv = vec2(along, across);
	} else if (abs(dot(wnrm.xz, vec2(0.7071, 0.7071))) > 0.6) {
		uv = vec2(across, wpos.y);
	} else {
		uv = vec2(along, wpos.y);
	}
	float grime = fbm(uv * 0.6 + wpos.y);
	vec3 c;
	float rough = 0.9;
	if (mode == 0) {
		vec2 b = uv / vec2(0.46, 0.16);
		float row = floor(b.y);
		b.x += mod(row, 2.0) * 0.5;
		vec2 f = fract(b);
		vec2 id = floor(b);
		float m = step(0.06, f.x) * step(f.x, 0.97) * step(0.1, f.y) * step(f.y, 0.92);
		float h = hash12(id);
		vec3 br = mix(brick_a, brick_b, h);
		br *= 0.85 + 0.3 * hash12(id + 7.3);
		if (h > 0.9) br = mix(br, vec3(0.22, 0.14, 0.1), 0.5); // over-fired headers
		c = mix(mortar * 0.8, br, m);
		// Damp algae line towards the water and soot towards the top.
		float wet = 1.0 - smoothstep(0.0, 0.35 + grime * 0.2, wpos.y);
		c = mix(c, algae, wet * 0.6);
		c *= 0.85 + 0.25 * grime;
		rough = mix(0.88, 0.5, wet);
	} else {
		// Dressed granite blocks ~1.2 m long with fine speckle.
		float bx = fract(uv.x / 1.25);
		float joint = smoothstep(0.0, 0.015, bx) * smoothstep(1.0, 0.985, bx);
		float speck = hash12(floor(uv * 40.0));
		c = granite * (0.85 + 0.25 * grime) * (0.9 + 0.2 * speck);
		c = mix(c * 0.45, c, joint);
		rough = 0.75;
	}
	ALBEDO = c;
	ROUGHNESS = rough;
}
