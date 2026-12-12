shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
// Camera-facing glow: hot core, soft halo and optional star rays. Used for projectile heads,
// muzzle flashes and impact pops. Works as a mesh (per-instance tint/energy) and as a particle
// draw pass (COLOR from the particle colour ramp multiplies the tint).

instance uniform vec4 tint : source_color = vec4(1.0);
instance uniform float energy = 3.0;
instance uniform float rays = 0.0;      // number of star rays (0 = none)
instance uniform float spin = 0.0;
uniform vec4 core_color : source_color = vec4(1.0, 0.97, 0.9, 1.0);

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0), vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0), vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0), vec4(0.0, 0.0, 0.0, 1.0));
}

void fragment() {
	vec2 uv = UV * 2.0 - 1.0;
	float r = length(uv);
	float core = exp(-r * r * 28.0);
	float halo = exp(-r * 4.5) * (1.0 - smoothstep(0.7, 1.0, r));
	float star = 0.0;
	if (rays > 0.5) {
		float ang = atan(uv.y, uv.x) + spin + TIME * 0.6;
		star = pow(abs(cos(ang * rays * 0.5)), 24.0) * (1.0 - smoothstep(0.0, 1.0, r)) * 0.9;
	}
	float a = core + halo * 0.8 + star;
	vec3 base = tint.rgb * COLOR.rgb;
	vec3 c = mix(base, core_color.rgb, clamp(core * 1.2, 0.0, 1.0));
	ALBEDO = c * energy;
	ALPHA = clamp(a * tint.a * COLOR.a, 0.0, 1.0);
}
