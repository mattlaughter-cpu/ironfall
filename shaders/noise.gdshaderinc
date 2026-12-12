// Shared noise helpers for Ironfall shaders.
float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash12(i), hash12(i + vec2(1.0, 0.0)), u.x),
	           mix(hash12(i + vec2(0.0, 1.0)), hash12(i + vec2(1.0, 1.0)), u.x), u.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 5; i++) {
		v += a * vnoise(p);
		p = p * 2.03 + vec2(17.1, 9.2);
		a *= 0.5;
	}
	return v;
}

// Thin crack lines from the ridges of a noise field.
float cracks(vec2 p) {
	float n = fbm(p);
	float r = 1.0 - abs(n * 2.0 - 1.0);
	return smoothstep(0.93, 0.985, r);
}

// Voronoi distance (cell edges), returns distance to nearest edge-ish.
vec2 voronoi(vec2 p) {
	vec2 n = floor(p);
	vec2 f = fract(p);
	float md = 8.0;
	float md2 = 8.0;
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 g = vec2(float(i), float(j));
			vec2 o = vec2(hash12(n + g), hash12(n + g + 19.7));
			vec2 r = g + o - f;
			float d = dot(r, r);
			if (d < md) { md2 = md; md = d; } else if (d < md2) { md2 = d; }
		}
	}
	return vec2(sqrt(md), sqrt(md2) - sqrt(md));
}

vec3 desaturate(vec3 c, float amt) {
	float l = dot(c, vec3(0.299, 0.587, 0.114));
	return mix(c, vec3(l), amt);
}
