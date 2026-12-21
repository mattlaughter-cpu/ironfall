shader_type spatial;
render_mode cull_back, blend_mix, depth_draw_opaque;
// Industrial canal oil: black crude with a slow viscous crawl, brown scum at the banks,
// and a thin iridescent slick that picks up quay lamps. Mesh UVs (map.gd _canal_strip):
// UV.x bank to bank, UV.y metres along the channel.

#include "res://shaders/noise.gdshaderinc"

uniform vec3 deep : source_color = vec3(0.028, 0.018, 0.010);
uniform vec3 shallow : source_color = vec3(0.09, 0.055, 0.022);
uniform vec3 silt : source_color = vec3(0.14, 0.09, 0.035);
uniform vec3 sky_tint : source_color = vec3(0.85, 0.48, 0.18);
uniform vec3 lamp_col : source_color = vec3(1.0, 0.68, 0.28);
uniform float canal_width = 6.2;
uniform float self_lit = 0.16;
uniform float flow_speed = 0.22;
uniform float lamp_spacing = 24.0;
uniform float lamp_offset = 141.42;
uniform float lamp_k_min = 0.5;
uniform float lamp_k_max = 4.5;

float ripple_h(vec2 q, float t) {
	// Heavy swell, slow. Oil does not chop like water.
	float h = sin(q.y * 0.85 - t * 0.7 + sin(q.x * 0.45 + t * 0.25) * 1.1) * 0.28;
	h += sin(q.y * 0.4 + q.x * 0.7 - t * 0.45) * 0.18;
	h += vnoise(q * vec2(0.9, 0.45) + vec2(0.0, -t * 0.35)) * 0.45;
	return h;
}

vec3 iridescence(float ndv, float n) {
	// Thin-film oil rainbow, kept dull so it reads as slick not soap.
	float p = ndv * 6.28318 + n * 4.0;
	return vec3(
		0.55 + 0.45 * sin(p),
		0.45 + 0.40 * sin(p + 2.1),
		0.35 + 0.50 * sin(p + 4.2)
	) * 0.22;
}

void fragment() {
	vec2 q = vec2((UV.x - 0.5) * canal_width, UV.y);
	float t = TIME;
	vec2 flow = vec2(0.0, -t * flow_speed);

	float edge = abs(UV.x - 0.5) * 2.0;
	float n1 = fbm(q * vec2(0.18, 0.05) + flow * 0.08);
	vec3 c = mix(deep, shallow, smoothstep(0.15, 0.85, n1 * 0.5 + edge * 0.35));
	c = mix(c, silt, smoothstep(0.78, 1.0, edge) * 0.55);

	float e = 0.16;
	float h0 = ripple_h(q, t);
	float hx = ripple_h(q + vec2(e, 0.0), t);
	float hz = ripple_h(q + vec2(0.0, e), t);
	vec3 n_c = normalize(vec3(h0 - hx, 2.4, h0 - hz));
	vec3 dir = vec3(0.7071, 0.0, 0.7071);
	vec3 side = vec3(-0.7071, 0.0, 0.7071);
	vec3 n_w = normalize(side * n_c.x + vec3(0.0, n_c.y, 0.0) + dir * n_c.z);
	NORMAL = normalize((VIEW_MATRIX * vec4(n_w, 0.0)).xyz);

	float ph1 = q.y * 0.9 - t * 0.7 + sin(q.x * 0.5 + t * 0.25) * 1.1 + vnoise(q * 0.3) * 2.0;
	float crest = smoothstep(0.92, 0.995, sin(ph1)) * smoothstep(0.4, 0.75, vnoise(q * vec2(0.8, 0.4) + flow));

	float r1 = 1.0 - abs(vnoise(q * 0.7 + vec2(t * 0.12, -t * 0.22)) * 2.0 - 1.0);
	float r2 = 1.0 - abs(vnoise(q * 0.95 + vec2(-t * 0.1, -t * 0.16) + 5.3) * 2.0 - 1.0);
	float slick = smoothstep(0.72, 0.96, r1 * r2);

	float foam_n = fbm(q * vec2(0.9, 0.28) + vec2(0.0, -t * 0.18));
	float scum = smoothstep(0.82, 0.97, edge + foam_n * 0.14 + sin(q.y * 0.45 - t * 0.5) * 0.02);
	float flecks = smoothstep(0.72, 0.78, vnoise(q * vec2(3.2, 1.2) + flow * 2.0)) * 0.35;

	float along = UV.y - lamp_offset;
	float k = floor(along / lamp_spacing + 0.5);
	float d_along = along - k * lamp_spacing;
	float bank = mod(k, 2.0) < 0.5 ? 0.13 : 0.87;
	float d_across = (UV.x - bank) * canal_width;
	float has_lamp = step(lamp_k_min, abs(k)) * step(abs(k), lamp_k_max);
	float streak = exp(-d_along * d_along / 5.5) * exp(-d_across * d_across / 12.0) * has_lamp;
	float shimmer = 0.35 + smoothstep(0.3, 0.8, h0 * 0.6 + vnoise(q * vec2(2.2, 0.9) + vec2(0.0, t * 0.8)) * 0.5);
	float lamp_r = streak * shimmer;

	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.4);
	vec3 film = iridescence(fres, vnoise(q * 0.35 + flow * 0.2));

	vec3 alb = mix(c, silt * 1.15, clamp(scum * 0.85 + flecks * 0.25, 0.0, 1.0));
	alb += film * slick * 0.55;
	ALBEDO = alb;
	ROUGHNESS = mix(0.18, 0.55, scum);
	METALLIC = mix(0.55, 0.12, scum);
	SPECULAR = 0.85;

	vec3 em = alb * self_lit;
	em += film * slick * 0.28;
	em += sky_tint * (crest * 0.08 + fres * 0.22);
	em += lamp_col * lamp_r * 1.35;
	em += silt * scum * 0.04;
	EMISSION = em;
}
