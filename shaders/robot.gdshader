shader_type spatial;
// Automaton skin for the RobotExpressive rig: brushed metal with hammered micro-variation,
// a hit-flash like the mech shader, and an optional glowing "lantern" mode for the head screen.

uniform vec3 base_color : source_color = vec3(0.8, 0.6, 0.3);
uniform float metal = 0.85;
uniform float rough = 0.35;
uniform vec3 glow_color : source_color = vec3(1.0, 0.7, 0.3);
uniform float glow = 0.0;          // >0: emissive lantern glass
uniform float pulse_speed = 1.6;
instance uniform float hit_flash = 0.0;

varying vec3 obj_pos;

float hash(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

void vertex() {
	obj_pos = VERTEX;
}

void fragment() {
	// Hammered / brushed variation so flat-shaded panels don't look like plastic.
	float n = hash(floor(obj_pos * 2400.0));
	float streak = sin(obj_pos.y * 9000.0 + n * 3.0) * 0.5 + 0.5;
	vec3 col = base_color * (0.9 + 0.12 * n) * (0.96 + 0.06 * streak);
	ALBEDO = col;
	METALLIC = metal;
	ROUGHNESS = clamp(rough + (n - 0.5) * 0.12, 0.05, 1.0);
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	if (glow > 0.0) {
		// Lantern glass: hot core with a slow breathing pulse and scanlines.
		float pulse = 0.85 + 0.15 * sin(TIME * pulse_speed * 6.2831);
		float scan = 0.9 + 0.1 * sin(obj_pos.y * 4200.0 - TIME * 6.0);
		ALBEDO = glow_color * 0.4;
		METALLIC = 0.0;
		ROUGHNESS = 0.15;
		EMISSION = glow_color * glow * pulse * scan * (0.8 + 0.6 * fres);
	} else {
		EMISSION = glow_color * fres * 0.06;
	}
	EMISSION += vec3(1.0, 0.95, 0.85) * hit_flash * 0.9;
}
