shader_type spatial;
render_mode cull_back, shadows_disabled;
// Bolt-on hardware glow: emissive lamp / coil / vent with an optional slow pulse and a
// white-hot facing core so it reads as a light source, not a flat sticker.

uniform vec4 color : source_color = vec4(0.3, 0.7, 1.0, 1.0);
uniform float energy = 3.0;
uniform float pulse = 0.0;   // 0 = steady, 0.4 = +-40 % breathing
uniform float speed = 2.0;
uniform float core = 0.35;   // how much the facing centre whitens

void fragment() {
	float ph = NODE_POSITION_WORLD.x * 0.7 + NODE_POSITION_WORLD.z * 0.31;
	float p = 1.0 + pulse * sin(TIME * speed + ph);
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	vec3 c = mix(color.rgb, vec3(1.0, 0.97, 0.9), core * facing * facing);
	ALBEDO = color.rgb * 0.2;
	ROUGHNESS = 0.25;
	METALLIC = 0.0;
	SPECULAR = 0.7;
	EMISSION = c * energy * p;
}
