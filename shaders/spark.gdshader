shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
// Streaky spark for particle bursts. Draw pass is a thin tall QuadMesh; the particle system aligns
// local Y to the velocity (TRANSFORM_ALIGN_Z_BILLBOARD_Y_TO_VELOCITY), so sparks read as fast hot
// streaks instead of round puffs. COLOR comes from the particle colour ramp.

uniform float energy = 5.0;
uniform vec4 core_color : source_color = vec4(1.0, 0.96, 0.85, 1.0);

void fragment() {
	vec2 uv = UV * 2.0 - 1.0;
	float across = exp(-uv.x * uv.x * 9.0);
	float along = 1.0 - smoothstep(0.2, 1.0, abs(uv.y));
	float a = across * along;
	vec3 c = mix(COLOR.rgb, core_color.rgb, across * across * 0.6);
	ALBEDO = c * energy;
	ALPHA = clamp(a * COLOR.a, 0.0, 1.0);
}
