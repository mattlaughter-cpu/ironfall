shader_type spatial;
render_mode unshaded, depth_draw_never, depth_test_disabled, cull_disabled, blend_mix, shadows_disabled, fog_disabled;
// Fog of war: a full-screen pass that rebuilds each pixel's world position from depth and darkens
// whatever the team's vision texture says is unseen.

uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform sampler2D vision_tex : filter_linear;
uniform float map_half = 120.0;
uniform float strength = 0.62;
uniform vec3 tint : source_color = vec3(0.03, 0.035, 0.06);

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

void fragment() {
	float depth = texture(depth_tex, SCREEN_UV).x;
	vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, depth);
	vec4 view = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	view.xyz /= view.w;
	vec3 world = (INV_VIEW_MATRIX * vec4(view.xyz, 1.0)).xyz;
	vec2 uv = (world.xz + map_half) / (2.0 * map_half);
	float v = texture(vision_tex, uv).r;
	// Off-map / sky (including League-style building cutaway holes): do not paint FoW.
	// Those pixels reconstruct to garbage world XZ; treating them as unseen turns the
	// locked-camera view into a black disc around the hero.
	float outside = step(1.0, max(abs(uv.x - 0.5), abs(uv.y - 0.5)) * 2.0);
	// Sky / discarded cutaway: reconstructed ray is at the far plane. AMD in particular
	// was painting those as unseen (black disc around a locked follow camera).
	// No early `return` — GDShader forbids it in fragment(); branch instead.
	bool skip = length(view.xyz) > 380.0 || outside > 0.5;
	if (skip) {
		ALPHA = 0.0;
	} else {
		ALBEDO = tint;
		ALPHA = (1.0 - smoothstep(0.0, 1.0, v)) * strength;
	}
}
