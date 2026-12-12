shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
// Billboard particle: soft fire / spark puff. COLOR from the particle process drives tint.

#include "res://shaders/noise.gdshaderinc"

uniform float softness = 1.0;
uniform float noise_scale = 3.0;
uniform float intensity = 1.6;

varying float rnd;

void vertex() {
	rnd = INSTANCE_CUSTOM.x;
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0), vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0), vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0), vec4(0.0, 0.0, 0.0, 1.0));
}

void fragment() {
	vec2 uv = UV * 2.0 - 1.0;
	float r = length(uv);
	float n = fbm(UV * noise_scale + rnd * 13.0 + vec2(0.0, -TIME * 0.9));
	float a = smoothstep(1.0, 0.2 * softness, r + (n - 0.5) * 0.7);
	ALBEDO = COLOR.rgb * (0.5 + n * 0.9) * intensity;
	ALPHA = a * COLOR.a;
}
