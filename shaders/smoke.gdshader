shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
// Billboard steam / smoke puff. Lit by the scene (so it glows near lamps and fires and sits dark
// in the alleys instead of reading as white discs), with a fake spherical normal for volume,
// wispy noise erosion that billows over time, translucency, and a soft fade where it meets the
// ground or a wall.

#include "res://shaders/noise.gdshaderinc"

uniform sampler2D depth_tex : hint_depth_texture, filter_linear;
uniform float soft_distance = 1.2;

varying float rnd;

void vertex() {
	rnd = INSTANCE_CUSTOM.x;
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0), vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0), vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0), vec4(0.0, 0.0, 0.0, 1.0));
}

void fragment() {
	vec2 uv = UV * 2.0 - 1.0;
	float r = length(uv);
	vec2 drift = vec2(TIME * 0.04, -TIME * 0.07);
	float n = fbm(UV * 2.3 + rnd * 7.0 + drift);
	float n2 = fbm(UV * 6.0 - rnd * 3.0 + drift * 1.7);
	// Billowy body with eroded, wispy edges.
	float body = smoothstep(1.0, 0.15, r + (n - 0.5) * 0.95);
	float wisps = smoothstep(0.25, 0.75, n2);
	float a = body * mix(0.55, 1.0, wisps);
	a *= smoothstep(1.0, 0.75, r);

	// Soft particles: fade where the puff intersects opaque geometry.
	float scene_z = texture(depth_tex, SCREEN_UV).r;
	vec4 sp = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, scene_z, 1.0);
	sp.xyz /= sp.w;
	float soft = clamp((VERTEX.z - sp.z) / soft_distance, 0.0, 1.0);
	a *= soft;

	// Fake sphere normal for volumetric lighting, perturbed by the billows.
	vec3 nrm = normalize(vec3(uv * 0.9 + (vec2(n, n2) - 0.5) * 0.8, max(0.25, sqrt(max(0.0, 1.0 - r * r)))));
	NORMAL = nrm;
	float shade = 0.75 + 0.25 * n2;
	ALBEDO = COLOR.rgb * shade * 0.9;
	BACKLIGHT = COLOR.rgb * 0.45;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	// A touch of self-illumination so puffs never go fully black in shadow.
	EMISSION = COLOR.rgb * 0.035;
	ALPHA = clamp(a * COLOR.a * 0.8, 0.0, 1.0);
}
