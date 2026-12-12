shader_type spatial;
render_mode cull_back;
// Canal embankment: soot-stained red brick wall faces with a damp algae line at the foot (mode 0)
// or dressed granite coping and step blocks (mode 1), from the CC0 photographic sets. Each box
// is mapped along its own length axis so the courses follow the canal round its bends.

#include "res://shaders/noise.gdshaderinc"
#include "res://shaders/pbr.gdshaderinc"

uniform int mode = 0; // 0 = brick, 1 = granite
uniform sampler2D brk_alb : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D brk_nor : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D brk_arm : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D stn_alb : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D stn_nor : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D stn_arm : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 algae : source_color = vec3(0.16, 0.22, 0.12);

varying vec3 wpos;
varying vec3 wnrm;
varying vec3 axis_z;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	axis_z = normalize(MODEL_MATRIX[2].xyz);
}

void fragment() {
	vec2 az = normalize(axis_z.xz + vec2(1e-4));
	vec2 ax = vec2(-az.y, az.x);
	float along = dot(wpos.xz, az);
	float across = dot(wpos.xz, ax);
	vec2 uv;
	if (abs(wnrm.y) > 0.6) {
		uv = vec2(along, across);
	} else if (abs(dot(wnrm.xz, az)) > 0.6) {
		uv = vec2(across, -wpos.y);
	} else {
		uv = vec2(along, -wpos.y);
	}
	float grime = fbm(uv * 0.6 + wpos.y);
	vec3 c;
	vec3 arm;
	vec3 tn;
	if (mode == 0) {
		vec2 buv = uv / 2.1;
		c = texture(brk_alb, buv).rgb;
		c = mix(c, desaturate(c, 0.5), 0.3) * vec3(0.92, 0.82, 0.78);
		arm = texture(brk_arm, buv).rgb;
		tn = texture(brk_nor, buv).rgb * 2.0 - 1.0;
		// Damp algae line toward the canal bed, soot higher up.
		float wet = 1.0 - smoothstep(0.0, 0.32 + grime * 0.25, wpos.y);
		c = mix(c, algae * (0.7 + dot(c, vec3(0.4))), wet * 0.65);
		c *= 0.78 + 0.3 * grime;
		arm.g = mix(arm.g, 0.45, wet);
	} else {
		vec2 suv = uv / 2.0;
		c = desaturate(texture(stn_alb, suv).rgb, 0.4) * vec3(0.82, 0.81, 0.8);
		arm = texture(stn_arm, suv).rgb;
		tn = texture(stn_nor, suv).rgb * 2.0 - 1.0;
		c *= 0.8 + 0.28 * grime;
	}
	vec3 nw = perturb(normalize(wnrm), wpos, uv, tn);
	NORMAL = normalize((VIEW_MATRIX * vec4(nw, 0.0)).xyz);
	ALBEDO = c;
	AO = arm.r;
	AO_LIGHT_AFFECT = 0.3;
	ROUGHNESS = arm.g;
}
