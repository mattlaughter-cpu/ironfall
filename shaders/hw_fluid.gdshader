shader_type spatial;
render_mode cull_disabled, shadows_disabled;
// Sloshing medical fluid inside a tank (a cylinder of local half height `half_h`). Everything above
// a wobbling fill line is cut away; the back faces seen through the cut read as the surface.

#include "res://shaders/noise.gdshaderinc"

uniform vec4 color : source_color = vec4(0.35, 1.0, 0.5, 1.0);
uniform float energy = 1.8;
uniform float fill = 0.62;
uniform float half_h = 0.5;

varying vec3 lp;

void vertex() {
	lp = VERTEX;
}

void fragment() {
	float ph = NODE_POSITION_WORLD.x * 1.3 + NODE_POSITION_WORLD.z;
	float lvl = -half_h + 2.0 * half_h * fill
		+ 0.07 * half_h * sin(TIME * 2.2 + lp.x * 9.0 / half_h + ph)
		+ 0.05 * half_h * sin(TIME * 3.3 + lp.z * 8.0 / half_h + ph * 1.7)
		+ 0.08 * half_h * sin(TIME * 1.1 + ph);
	if (lp.y > lvl) {
		discard;
	}
	float ang = atan(lp.z, lp.x);
	float b = vnoise(vec2(ang * 3.0, lp.y * 7.0 / half_h - TIME * 2.5));
	float bub = smoothstep(0.8, 0.88, b);
	float depth = smoothstep(-half_h, lvl, lp.y);
	ROUGHNESS = 0.1;
	SPECULAR = 0.8;
	if (!FRONT_FACING) {
		ALBEDO = color.rgb * 0.5;
		EMISSION = color.rgb * energy * 1.3;
	} else {
		ALBEDO = color.rgb * 0.3;
		EMISSION = color.rgb * energy * (0.55 + 0.6 * depth) + vec3(0.85, 1.0, 0.9) * bub * energy * 0.7;
	}
}
