shader_type spatial;
render_mode cull_back, blend_mix, depth_draw_opaque;
// Canal water: still, murky and dark, with a slow drift, soft lamp reflections and ragged wet
// banks that fade into the mud bed. Mesh UVs (map.gd _canal_strip): UV.x bank to bank,
// UV.y metres along the channel.

#include "res://shaders/noise.gdshaderinc"

uniform vec3 deep : source_color = vec3(0.035, 0.050, 0.046);
uniform vec3 shallow : source_color = vec3(0.105, 0.098, 0.062);
uniform vec3 foam : source_color = vec3(0.30, 0.24, 0.16);
uniform vec3 lamp_col : source_color = vec3(1.0, 0.66, 0.28);
uniform float canal_width = 6.2;
uniform float flow_speed = 0.35;
uniform float lamp_spacing = 24.0;
uniform float lamp_offset = 141.42;
uniform float lamp_k_min = 0.5;
uniform float lamp_k_max = 4.5;

float ripple_h(vec2 q, float t) {
	return vnoise(q * vec2(1.3, 0.8) + vec2(0.0, -t * flow_speed)) * 0.65
		+ vnoise(q * vec2(3.1, 2.0) + vec2(t * 0.12, -t * flow_speed * 2.2)) * 0.35;
}

void fragment() {
	vec2 q = vec2((UV.x - 0.5) * canal_width, UV.y);
	float t = TIME;
	float edge = abs(UV.x - 0.5) * 2.0;
	float ragged = edge + (fbm(q * vec2(0.9, 0.55)) - 0.5) * 0.45;

	vec3 c = mix(deep, shallow, smoothstep(0.35, 0.95, ragged));
	c *= 0.85 + 0.3 * fbm(q * vec2(0.3, 0.09) + vec2(0.0, -t * 0.03));
	float froth = smoothstep(0.74, 0.86, ragged) * smoothstep(0.45, 0.75, vnoise(q * vec2(3.0, 1.4) + vec2(0.0, -t * 0.25)));
	c = mix(c, foam, froth * 0.5);

	float e = 0.12;
	float h0 = ripple_h(q, t);
	float hx = ripple_h(q + vec2(e, 0.0), t);
	float hz = ripple_h(q + vec2(0.0, e), t);
	vec3 n_c = normalize(vec3((h0 - hx) * 0.55, 1.0, (h0 - hz) * 0.55));
	vec3 dir = vec3(0.7071, 0.0, 0.7071);
	vec3 side = vec3(-0.7071, 0.0, 0.7071);
	NORMAL = normalize((VIEW_MATRIX * vec4(side * n_c.x + vec3(0.0, n_c.y, 0.0) + dir * n_c.z, 0.0)).xyz);

	// Quay lamps broken up by the ripples.
	float along = UV.y - lamp_offset;
	float k = floor(along / lamp_spacing + 0.5);
	float d_along = along - k * lamp_spacing;
	float bank = mod(k, 2.0) < 0.5 ? 0.2 : 0.8;
	float d_across = (UV.x - bank) * canal_width;
	float has_lamp = step(lamp_k_min, abs(k)) * step(abs(k), lamp_k_max);
	float streak = exp(-d_along * d_along / 4.0) * exp(-d_across * d_across / 3.0) * has_lamp;

	ALBEDO = c;
	ROUGHNESS = mix(0.34, 0.8, froth);
	METALLIC = 0.0;
	SPECULAR = 0.3;
	EMISSION = c * 0.18 + lamp_col * streak * smoothstep(0.45, 0.8, h0) * 0.55;
	ALPHA = 1.0 - smoothstep(0.82, 1.0, ragged);
}
