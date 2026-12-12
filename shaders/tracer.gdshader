shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, world_vertex_coords;
// Projectile tracer / streak / lightning arc on a unit QuadMesh.
// Axial billboard: the quad is rebuilt in the vertex shader from UV so it always faces the camera
// while lying along the node's +Z axis (the node looks down -Z towards where it flies, so the
// streak trails out behind the head). Node scale: x = width, z = length.
// UV.y = 0 is the head (node origin), 1 the tail. Per-instance tint/energy so one material serves
// every team and style. jag > 0 turns the streak into a flickering lightning bolt.

#include "res://shaders/noise.gdshaderinc"

instance uniform vec4 tint : source_color = vec4(1.0);
instance uniform float energy = 4.0;
instance uniform float seed = 0.0;
uniform vec4 core_color : source_color = vec4(1.0, 0.97, 0.9, 1.0);
uniform float jag = 0.0;          // lightning zig-zag amount (0 = straight streak)
uniform float thickness = 0.55;   // core line width as a fraction of the quad
uniform float tail_power = 1.6;   // how fast the streak fades towards the tail

void vertex() {
	vec3 axis = MODEL_MATRIX[2].xyz;
	float len = length(axis);
	axis /= max(len, 1e-4);
	float wid = length(MODEL_MATRIX[0].xyz);
	vec3 center = MODEL_MATRIX[3].xyz;
	vec3 to_cam = normalize(INV_VIEW_MATRIX[3].xyz - center);
	vec3 side = cross(axis, to_cam);
	if (length(side) < 1e-3) {
		side = INV_VIEW_MATRIX[0].xyz;
	}
	side = normalize(side);
	// Back into model space: the node's own transform must not be applied a second time.
	vec3 world = center + axis * UV.y * len + side * (UV.x - 0.5) * wid;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(world, 1.0)).xyz;
}

void fragment() {
	float along = UV.y;
	float x = UV.x - 0.5;
	if (jag > 0.0) {
		// Stepped-in-time noise: the bolt re-strikes ~24 times a second.
		float t = floor(TIME * 24.0 + seed * 17.0);
		float n = vnoise(vec2(along * 7.0, t * 3.1 + seed * 11.0)) - 0.5;
		n += (vnoise(vec2(along * 23.0, t * 1.7 + seed * 5.0)) - 0.5) * 0.45;
		x -= n * jag * sin(along * 3.14159);
	}
	float w = thickness * 0.5 * mix(1.0, 0.35, along);
	float d = abs(x) / max(w, 1e-3);
	float core = exp(-d * d * 6.0);
	float glow = exp(-d * 1.6) * 0.55;
	float fade_tail = pow(clamp(1.0 - along, 0.0, 1.0), tail_power);
	float fade_head = smoothstep(0.0, 0.035, along);
	float a = (core + glow) * fade_tail * fade_head;
	vec3 c = mix(tint.rgb, core_color.rgb, core * core * 0.85);
	ALBEDO = c * energy;
	ALPHA = clamp(a * tint.a, 0.0, 1.0);
}
