// Shared PBR helpers for the photographic (Poly Haven, CC0) texture sets.
// Include AFTER noise.gdshaderinc (uses hash12 / vnoise).
//
//  - tex_var():     anti-tiling sample. Blends the texture with a rotated, offset copy of itself
//                   by a low-frequency mask so a 2 m tile never reads as a grid at MOBA zoom.
//  - perturb():     tangent-space normal map on ANY surface using screen-space derivatives
//                   (cotangent frame), so world- or road-space UVs work without mesh tangents.
//  - tri_*():       triplanar sampling (albedo / ARM / whiteout-blended normal) for props and
//                   rubble that have no useful UVs.
// Normal maps are OpenGL convention (+Y green), imported WITHOUT normal-map compression, so they
// are decoded here as rgb * 2 - 1.

vec2 rot2(vec2 p, float a) {
	float s = sin(a);
	float c = cos(a);
	return vec2(c * p.x - s * p.y, s * p.x + c * p.y);
}

// Mask in 0..1 used to pick between the two decorrelated samples.
float tile_mask(vec2 uv) {
	return smoothstep(0.35, 0.65, vnoise(uv * 0.23 + 7.3) * 0.7 + vnoise(uv * 0.71) * 0.3);
}

vec4 tex_var(sampler2D s, vec2 uv, float m) {
	vec4 a = texture(s, uv);
	vec4 b = texture(s, rot2(uv, 1.37) * 1.07 + vec2(0.37, 0.71));
	return mix(a, b, m);
}

vec3 nrm_var(sampler2D s, vec2 uv, float m) {
	vec3 a = texture(s, uv).rgb * 2.0 - 1.0;
	vec3 b = texture(s, rot2(uv, 1.37) * 1.07 + vec2(0.37, 0.71)).rgb * 2.0 - 1.0;
	// The second sample was rotated: rotate its tangent-space xy back so lighting stays coherent.
	b.xy = rot2(b.xy, -1.37);
	return normalize(mix(a, b, m));
}

// Tangent-space normal tn (z up) -> world normal, around world normal N at world position p
// with texture coordinate uv. Christian Schüler's cotangent frame.
vec3 perturb(vec3 N, vec3 p, vec2 uv, vec3 tn) {
	vec3 dp1 = dFdx(p);
	vec3 dp2 = dFdy(p);
	vec2 duv1 = dFdx(uv);
	vec2 duv2 = dFdy(uv);
	vec3 dp2perp = cross(dp2, N);
	vec3 dp1perp = cross(N, dp1);
	vec3 T = dp2perp * duv1.x + dp1perp * duv2.x;
	vec3 B = dp2perp * duv1.y + dp1perp * duv2.y;
	float invmax = inversesqrt(max(max(dot(T, T), dot(B, B)), 1e-12));
	// Godot UV v runs down the image; GL normal maps point +green up the image.
	return normalize(T * invmax * tn.x - B * invmax * tn.y + N * tn.z);
}

vec3 tri_weights(vec3 n, float sharp) {
	vec3 w = pow(abs(n), vec3(sharp));
	return w / max(w.x + w.y + w.z, 1e-5);
}

vec4 tri_tex(sampler2D s, vec3 p, vec3 w) {
	return texture(s, p.zy) * w.x + texture(s, p.xz) * w.y + texture(s, p.xy) * w.z;
}

// Whiteout-blended triplanar normal (Ben Golus). n = surface normal in the same space as p.
vec3 tri_nrm(sampler2D s, vec3 p, vec3 n, vec3 w) {
	vec3 tx = texture(s, p.zy).rgb * 2.0 - 1.0;
	vec3 ty = texture(s, p.xz).rgb * 2.0 - 1.0;
	vec3 tz = texture(s, p.xy).rgb * 2.0 - 1.0;
	tx = vec3(tx.xy + n.zy, abs(tx.z) * n.x);
	ty = vec3(ty.xy + n.xz, abs(ty.z) * n.y);
	tz = vec3(tz.xy + n.xy, abs(tz.z) * n.z);
	return normalize(tx.zyx * w.x + ty.xzy * w.y + tz.xyz * w.z);
}

// Flatten a tangent-space normal by amount (0 = unchanged, 1 = flat).
vec3 flatten_n(vec3 tn, float amt) {
	return normalize(mix(tn, vec3(0.0, 0.0, 1.0), clamp(amt, 0.0, 1.0)));
}

// Roof-tile UVs: courses run along the eaves and rows step down the slope, whatever way the roof
// faces. n = world normal. Flat roofs fall back to world XZ. Slope length is corrected by 1/n.y so
// steep roofs don't stretch the tiles.
vec2 roof_uv(vec3 p, vec3 n, float scale) {
	vec2 dn = n.xz;
	float l = length(dn);
	if (l < 0.15) {
		return p.xz / scale;
	}
	dn /= l;
	return vec2(dot(p.xz, vec2(-dn.y, dn.x)), -dot(p.xz, dn) / max(n.y, 0.3)) / scale;
}

// Shared roof look: terracotta clay tiles (most buildings) or the same tiles weathered to grey
// slate (pick 0..1 per building), with soot and lichen. Returns albedo; tn/ao are written out.
vec3 roof_tiles(sampler2D ra, sampler2D rn, sampler2D rm, vec2 uv, float pick, vec3 p, out vec3 tn, out float ao, out float rough) {
	float m = tile_mask(uv * 0.6);
	vec3 c = tex_var(ra, uv, m).rgb;
	tn = nrm_var(rn, uv, m);
	vec3 arm = tex_var(rm, uv, m).rgb;
	ao = arm.r;
	rough = arm.g;
	if (pick > 0.7) {
		// Blue-grey slate: same relief, cold and dark.
		c = desaturate(c, 0.9) * vec3(0.48, 0.5, 0.56);
	} else {
		// Terracotta, from fresh orange to old brown.
		c = mix(c * vec3(1.08, 0.92, 0.82), c * vec3(0.78, 0.66, 0.56), pick / 0.7);
	}
	// Lichen and soot patches.
	c = mix(c, c * vec3(0.72, 0.8, 0.6), smoothstep(0.62, 0.8, fbm(p.xz * 0.6 + 3.0)) * 0.5);
	c *= 0.82 + 0.3 * fbm(p.xz * 0.25);
	return c;
}
