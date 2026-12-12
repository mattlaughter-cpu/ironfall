shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
// Billboard smoke puff (alpha blended, fake top-lit shading).

#include "res://shaders/noise.gdshaderinc"

varying float rnd;

void vertex() {
	rnd = INSTANCE_CUSTOM.x;
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0), vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0), vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0), vec4(0.0, 0.0, 0.0, 1.0));
}

void fragment() {
	vec2 uv = UV * 2.0 - 1.0;
	float r = length(uv);
	float n = fbm(UV * 2.5 + rnd * 7.0 + vec2(TIME * 0.05, -TIME * 0.08));
	float a = smoothstep(1.0, 0.0, r + (n - 0.5) * 0.9);
	float shade = 0.55 + 0.45 * clamp(1.0 - uv.y * 0.6 + (n - 0.5), 0.0, 1.0);
	ALBEDO = COLOR.rgb * shade;
	ALPHA = a * COLOR.a * 0.85;
}
