shader_type spatial;
render_mode cull_back, blend_mix, depth_draw_opaque;
// Victorian canal water: murky jade-teal, flowing ripples, foam lapping at the embankments,
// soft caustic glints and shimmering reflections of the quay gas lamps.
// Mesh UVs (from map.gd _strip): UV.x runs across the canal (0..1 bank to bank),
// UV.y is metres along it.

#include "res://shaders/noise.gdshaderinc"

uniform vec3 deep : source_color = vec3(0.1, 0.31, 0.27);
uniform vec3 shallow : source_color = vec3(0.24, 0.42, 0.33);
uniform vec3 silt : source_color = vec3(0.36, 0.38, 0.24);
uniform vec3 sky_tint : source_color = vec3(0.95, 0.66, 0.36);
uniform vec3 lamp_col : source_color = vec3(1.0, 0.7, 0.34);
uniform float canal_width = 13.0;
uniform float self_lit = 0.32;     // keeps the water readable in the dusk grade
uniform float flow_speed = 0.6;    // metres / second along the canal
uniform float lamp_spacing = 24.0; // lamp reflections, alternating banks
uniform float lamp_offset = 141.42; // UV.y of lamp index 0 (canal centre)
uniform float lamp_k_min = 0.5;    // only reflect where lamps exist: lamp_k_min < |k| < lamp_k_max
uniform float lamp_k_max = 4.5;

float ripple_h(vec2 q, float t) {
	// q: x across, y along (metres). Flowing swell + cross chop + noise.
	float h = sin(q.y * 1.7 - t * 2.2 + sin(q.x * 0.9 + t * 0.6) * 1.4) * 0.35;
	h += sin(q.y * 0.9 + q.x * 1.3 - t * 1.4) * 0.25;
	h += vnoise(q * vec2(1.6, 0.8) + vec2(0.0, -t * 1.2)) * 0.6;
	return h;
}

void fragment() {
	vec2 q = vec2((UV.x - 0.5) * canal_width, UV.y);
	float t = TIME;
	vec2 flow = vec2(0.0, -t * flow_speed);

	// Body colour: deep jade channel, lighter silty shallows near the walls.
	float edge = abs(UV.x - 0.5) * 2.0;
	// Silt plumes stretched along the current.
	float n1 = fbm(q * vec2(0.22, 0.06) + flow * 0.12);
	vec3 c = mix(deep, shallow, smoothstep(0.2, 0.9, n1 * 0.55 + edge * 0.5));
	c = mix(c, silt, smoothstep(0.85, 1.0, edge) * 0.35);

	// Ripple normal from finite differences of the height field (canal space -> world -> view).
	float e = 0.12;
	float h0 = ripple_h(q, t);
	float hx = ripple_h(q + vec2(e, 0.0), t);
	float hz = ripple_h(q + vec2(0.0, e), t);
	vec3 n_c = normalize(vec3(h0 - hx, 1.6, h0 - hz));
	vec3 dir = vec3(0.7071, 0.0, 0.7071);
	vec3 side = vec3(-0.7071, 0.0, 0.7071);
	vec3 n_w = normalize(side * n_c.x + vec3(0.0, n_c.y, 0.0) + dir * n_c.z);
	NORMAL = normalize((VIEW_MATRIX * vec4(n_w, 0.0)).xyz);

	// Bright moving ripple crests so it reads as water from the top-down camera.
	// Thin glinting wavefront lines (two crossing sets), broken up so they don't tile.
	float ph1 = q.y * 1.7 - t * 2.2 + sin(q.x * 0.9 + t * 0.6) * 1.4 + vnoise(q * 0.45) * 3.0;
	float ph2 = q.y * 1.1 + q.x * 1.6 - t * 1.5 + vnoise(q * 0.6 + 3.1) * 2.5;
	float crest = smoothstep(0.95, 0.999, sin(ph1)) * smoothstep(0.45, 0.8, vnoise(q * vec2(1.2, 0.6) + flow));
	crest += smoothstep(0.96, 0.999, sin(ph2)) * smoothstep(0.5, 0.8, vnoise(q * 0.9 - flow + 9.0)) * 0.6;

	// Caustic-like dancing glints.
	// Organic caustic web: product of two drifting ridged-noise layers.
	float r1 = 1.0 - abs(vnoise(q * 1.1 + vec2(t * 0.35, -t * 0.6)) * 2.0 - 1.0);
	float r2 = 1.0 - abs(vnoise(q * 1.4 + vec2(-t * 0.3, -t * 0.45) + 5.3) * 2.0 - 1.0);
	float caustic = smoothstep(0.75, 0.98, r1 * r2) * smoothstep(0.35, 0.7, vnoise(q * 0.2 - flow * 0.5));

	// Foam and scum lapping against the embankment walls, plus drifting flecks.
	float foam_n = fbm(q * vec2(1.2, 0.35) + vec2(0.0, -t * 0.5));
	float foam = smoothstep(0.9, 0.985, edge + foam_n * 0.1 + sin(q.y * 0.8 - t * 1.6) * 0.012);
	float flecks = smoothstep(0.7, 0.76, vnoise(q * vec2(4.0, 1.6) + flow * 4.0)) * smoothstep(0.55, 0.75, vnoise(q * 0.3 + flow)) * 0.5;

	// Warm reflections of the quay gas lamps (alternating banks), broken up by the ripples.
	float along = UV.y - lamp_offset;
	float k = floor(along / lamp_spacing + 0.5);
	float d_along = along - k * lamp_spacing;
	float bank = mod(k, 2.0) < 0.5 ? 0.13 : 0.87;
	float d_across = (UV.x - bank) * canal_width;
	float has_lamp = step(lamp_k_min, abs(k)) * step(abs(k), lamp_k_max);
	float streak = exp(-d_along * d_along / 4.0) * exp(-d_across * d_across / 9.0) * has_lamp;
	float shimmer = 0.4 + smoothstep(0.35, 0.85, h0 * 0.7 + vnoise(q * vec2(3.0, 1.2) + vec2(0.0, t * 2.0)) * 0.6);
	float lamp_r = streak * shimmer;

	// Fresnel amber dusk sheen so grazing angles brighten instead of going black.
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);

	vec3 alb = mix(c, vec3(0.62, 0.66, 0.54), clamp(foam * 0.7 + flecks * 0.3, 0.0, 1.0));
	alb += vec3(0.05, 0.07, 0.05) * crest;
	ALBEDO = alb;
	ROUGHNESS = mix(0.08, 0.6, foam);
	METALLIC = 0.0;
	SPECULAR = 0.65;

	vec3 em = alb * self_lit;
	em += vec3(0.6, 0.82, 0.66) * caustic * 0.22;
	em += sky_tint * (crest * 0.14 + fres * 0.3);
	em += lamp_col * lamp_r * 1.6;
	em += vec3(0.9, 0.85, 0.7) * foam * 0.05;
	EMISSION = em;
}
