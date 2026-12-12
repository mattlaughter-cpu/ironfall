shader_type spatial;
// Steampunk mech skin for the Quaternius atlases (green paint / grey metal / orange trim / rust).
// Each platform passes its own palette so the four frames read as different machines:
//   green paint  -> team enamel (amount per platform; else bare light metal)
//   light grey   -> light_metal, mid grey -> mid_metal, dark -> dark_metal
//   orange trim  -> trim (optionally glowing)
// On top of the atlas: riveted plate seams, worn bright edges, soot rising from the feet,
// per-plate roughness/tone variation and a few team-enamel plates. Patterns live in the mesh's
// REST pose (CUSTOM0 = bind-pose position + height 0..1, CUSTOM1 = bind-pose normal, baked by
// platform_parts.rest_mesh) so seams stay glued to the plates while the limbs animate. Meshes
// without the bake (e.g. a raw FBX copy) fall back to the skinned local position.

#include "res://shaders/noise.gdshaderinc"
#include "res://shaders/pbr.gdshaderinc"

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap;
uniform vec3 enamel : source_color = vec3(0.12, 0.25, 0.55);
uniform float enamel_amount = 1.0;
uniform vec3 light_metal : source_color = vec3(0.8, 0.6, 0.3);
uniform vec3 mid_metal : source_color = vec3(0.3, 0.29, 0.28);
uniform vec3 dark_metal : source_color = vec3(0.09, 0.085, 0.08);
uniform vec3 trim : source_color = vec3(0.72, 0.38, 0.2);
uniform float trim_glow = 0.0;
uniform float light_metallic = 0.9;
uniform float patina = 0.55;
uniform vec3 team_glow : source_color = vec3(0.25, 0.62, 1.0);
instance uniform float hit_flash = 0.0;
// Photographic detail (CC0 rust set), triplanar in mesh space. Quaternius meshes are ~0.07 units
// across under a x100 skeleton, so ~40 tiles per unit is about one tile per metre on screen.
uniform sampler2D rust_alb : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rust_nor : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D plate_arm : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float detail_scale = 40.0;
uniform float detail_strength = 0.55;
// Plating: mesh units -> model metres (a Quaternius mech is ~0.065 units / ~6.3 model units tall).
uniform float rest_scale = 97.0;
uniform vec2 plate_size = vec2(0.95, 0.62);
uniform float seam_width = 0.022;
uniform float rivet_spacing = 0.2;
uniform float rivet_radius = 0.042;
uniform float plating = 1.0;          // seam + rivet strength
uniform float edge_wear = 0.8;        // bright chipped edges
uniform float soot = 0.75;            // soot / oil grime rising from the feet
uniform float soot_height = 0.34;     // fraction of body height
uniform float team_plates = 0.3;      // chance a grey plate is team enamel

varying vec3 lpos;
varying vec3 lnrm;
varying vec4 rest;
varying vec3 rest_n;

void vertex() {
	lpos = VERTEX;
	lnrm = NORMAL;
	if (dot(CUSTOM1.xyz, CUSTOM1.xyz) > 0.25) {
		rest = CUSTOM0;
		rest_n = CUSTOM1.xyz;
	} else {
		float hw = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y - NODE_POSITION_WORLD.y;
		rest = vec4(VERTEX, clamp(hw / 5.0, 0.0, 1.0));
		rest_n = NORMAL;
	}
}

vec3 rgb2hsv(vec3 c) {
	vec4 K = vec4(0.0, -1.0 / 3.0, 2.0 / 3.0, -1.0);
	vec4 p = mix(vec4(c.bg, K.wz), vec4(c.gb, K.xy), step(c.b, c.g));
	vec4 q = mix(vec4(p.xyw, c.r), vec4(c.r, p.yzx), step(p.x, c.r));
	float d = q.x - min(q.w, q.y);
	float e = 1.0e-10;
	return vec3(abs(q.z + (q.w - q.y) / (6.0 * d + e)), d / (q.x + e), q.x);
}

void fragment() {
	vec3 c = texture(albedo_tex, UV).rgb;
	vec3 hsv = rgb2hsv(c);
	float h = hsv.x;
	float s = hsv.y;
	float v = hsv.z;
	float green = smoothstep(0.12, 0.22, s) * (1.0 - smoothstep(0.03, 0.06, abs(h - 0.42) - 0.08));
	float orange = smoothstep(0.45, 0.6, s) * (1.0 - smoothstep(0.02, 0.05, abs(h - 0.08) - 0.03)) * step(0.45, v);
	float rust = smoothstep(0.35, 0.5, s) * (1.0 - smoothstep(0.02, 0.05, abs(h - 0.07) - 0.04)) * (1.0 - step(0.45, v));
	float grey = clamp(1.0 - green - orange - rust, 0.0, 1.0);

	// --- Rest-space plating: staggered plates on the dominant axis of the bind-pose normal.
	vec3 rn = normalize(rest_n);
	vec3 rp = rest.xyz * rest_scale;
	vec3 an = abs(rn);
	vec2 pp;
	float axis;
	if (an.x > an.y && an.x > an.z) { pp = rp.yz; axis = 1.0; }
	else if (an.y > an.z) { pp = rp.xz; axis = 2.0; }
	else { pp = rp.xy; axis = 3.0; }
	vec2 q = pp / plate_size;
	q.x += step(1.0, mod(floor(q.y), 2.0)) * 0.5;
	vec2 pid = floor(q) + axis * 31.7;
	vec2 lc = fract(q) * plate_size;
	vec2 de = min(lc, plate_size - lc);
	float dist = min(de.x, de.y);
	float aa = max(fwidth(dist), 1e-4);
	float seam = (1.0 - smoothstep(seam_width, seam_width + aa * 1.5, dist)) * plating;
	float bevel = (1.0 - smoothstep(seam_width + aa, seam_width * 3.5 + aa, dist)) * (1.0 - seam);
	float prnd = hash12(pid);
	float prnd2 = hash12(pid + 7.3);
	// Rivet rows just inside each plate edge (skipped on some plates so it isn't wallpaper).
	float inset = seam_width + rivet_radius * 1.7;
	float r1 = length(vec2(de.x - inset, (fract(lc.y / rivet_spacing) - 0.5) * rivet_spacing));
	float r2 = length(vec2(de.y - inset, (fract(lc.x / rivet_spacing) - 0.5) * rivet_spacing));
	float rv = min(r1, r2);
	float raa = max(fwidth(rv), 1e-4);
	float rivet = (1.0 - smoothstep(rivet_radius - raa, rivet_radius + raa, rv)) * step(0.3, prnd2) * plating;
	float rivet_ring = (1.0 - smoothstep(rivet_radius, rivet_radius * 1.8 + raa, rv)) * (1.0 - rivet) * step(0.3, prnd2) * plating;
	float rivet_top = clamp(1.0 - rv / rivet_radius, 0.0, 1.0);

	float hammer = vnoise(UV * 400.0) * 0.5 + vnoise(UV * 90.0) * 0.5;
	vec3 metal = mix(dark_metal, mid_metal, smoothstep(0.15, 0.4, v));
	float lightness = smoothstep(0.5, 0.75, v);
	metal = mix(metal, light_metal, lightness);
	metal *= 0.88 + hammer * 0.2;
	metal *= 0.93 + prnd * 0.14;   // plate-to-plate tone

	vec3 paint = enamel * (0.55 + v * 0.75);
	vec3 panel_metal = light_metal * (0.6 + v * 0.5);
	vec3 painted = mix(panel_metal, paint, enamel_amount);
	vec3 trimc = trim * (0.7 + v * 0.4);
	vec3 rustc = c * vec3(0.9, 0.75, 0.6);

	vec3 col = metal * grey + painted * green + trimc * orange + rustc * rust;
	// A few grey plates carry the team enamel (stencilled livery), more on enamel-heavy frames.
	float tplate = step(1.0 - team_plates * (0.4 + enamel_amount * 0.6), prnd) * grey * (1.0 - lightness * 0.6) * step(0.18, v);
	col = mix(col, enamel * (0.5 + v * 0.8), tplate * 0.85);
	float pat = smoothstep(0.68, 0.8, fbm(UV * 18.0 + rp.xz * 0.2)) * (grey * lightness + orange + green * (1.0 - enamel_amount)) * patina;
	col = mix(col, vec3(0.24, 0.44, 0.38), pat * 0.6);
	// Brushed grain, edge grime and cavity shade so panels don't read as flat colour.
	float grain = 0.5 + 0.5 * sin(dot(pp, vec2(0.3, 1.0)) * 28.0 + vnoise(UV * 220.0) * 8.0);
	float cavity = fbm(rp.xz * 0.6 + UV * 8.0);
	float grime = smoothstep(0.62, 0.92, fbm(UV * 46.0 + rp.xy * 0.4));
	col *= 0.9 + 0.12 * grain;
	col *= mix(1.0, 0.72, smoothstep(0.45, 0.8, cavity) * 0.55);
	col = mix(col, col * vec3(0.55, 0.5, 0.42), grime * (0.25 + rust));

	// Photographic rust and pitting (rest space, so it no longer swims over animated limbs).
	vec3 tw = tri_weights(rn, 4.0);
	vec3 tp = rest.xyz * detail_scale;
	vec3 rtex = tri_tex(rust_alb, tp, tw).rgb;
	float rarm = tri_tex(plate_arm, tp * 0.5, tw).g;
	float corrode = clamp(grime * 0.7 + rust * 0.8 + smoothstep(0.7, 0.9, cavity) * 0.3 + seam * 0.25, 0.0, 1.0) * detail_strength;
	col = mix(col, rtex * vec3(0.62, 0.48, 0.38), corrode * 0.7);
	col *= 0.9 + (dot(rtex, vec3(0.33)) - 0.3) * 0.35 * detail_strength;

	// Worn edges: plate bevels and sharp creases chip back to bright bare metal.
	float crease = clamp(length(fwidth(rn)) * 2.2, 0.0, 1.0);
	float chip = smoothstep(0.35, 0.65, vnoise(pp * 9.0 + prnd * 13.0));
	float wear = clamp((bevel * 0.7 + crease) * chip, 0.0, 1.0) * edge_wear * (1.0 - orange * trim_glow * 0.5);
	vec3 bare = mix(vec3(0.62, 0.6, 0.56), light_metal * 1.25 + 0.08, 0.45);
	col = mix(col, bare, wear * 0.55);
	// Seams: dark oily gaps; rivets: domed heads with a dark collar and a hot spot on top.
	col *= 1.0 - seam * 0.72;
	col *= 1.0 - rivet_ring * 0.35;
	col = mix(col, mix(col * 1.3, bare, 0.35) * (0.75 + rivet_top * 0.6), rivet * 0.85);
	// Oil weeping down from the seams.
	float drip = smoothstep(0.55, 0.9, vnoise(vec2(pp.x * 5.0 + prnd * 9.0, rest.w * 6.0))) * (1.0 - smoothstep(0.0, 0.35, de.y)) * 0.4;
	col *= 1.0 - drip * plating * 0.45;
	// Soot and road grime climbing from the feet.
	float sn = fbm(pp * 1.7 + vec2(prnd2 * 3.0, 0.0));
	float sooty = (1.0 - smoothstep(soot_height * (0.45 + sn * 0.9), soot_height * (0.9 + sn * 1.1), rest.w)) * soot;
	col = mix(col, vec3(0.045, 0.04, 0.035) + col * 0.15, sooty * 0.78);

	vec3 nd = tri_nrm(rust_nor, tp, rn, tw);
	vec3 ln = normalize(lnrm);
	vec3 nl = normalize(ln + (nd - rn) * detail_strength * (0.35 + corrode));
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(mat3(MODEL_MATRIX) * nl), 0.0)).xyz);
	ALBEDO = col;
	float barem = grey * lightness + green * (1.0 - enamel_amount);
	float met = barem * light_metallic + grey * (1.0 - lightness) * 0.55 + orange * 0.85 + green * enamel_amount * 0.25 - pat * 0.6;
	met = mix(met, 0.95, max(wear, rivet) * 0.8) - tplate * 0.4;
	METALLIC = clamp(met * (1.0 - sooty * 0.6) * (1.0 - seam * 0.5), 0.0, 1.0);
	float rough = mix(0.42, 0.22, barem) + green * enamel_amount * 0.08 + rust * 0.35 + (1.0 - grain) * 0.08 + pat * 0.25 + grime * 0.15 + corrode * 0.3 + (rarm - 0.5) * 0.2;
	rough += (prnd - 0.5) * 0.16 + tplate * 0.1 + seam * 0.35 + sooty * 0.35 - wear * 0.2 - rivet * 0.15;
	ROUGHNESS = clamp(rough, 0.08, 1.0);
	SPECULAR = mix(0.5, 0.85, max(barem, wear));
	AO = 1.0 - seam * 0.6 - rivet_ring * 0.3;
	AO_LIGHT_AFFECT = 0.4;
	RIM = 0.3;
	RIM_TINT = 0.7;
	EMISSION = team_glow * orange * (0.2 + trim_glow) * (1.0 - sooty * 0.5) + vec3(1.0, 0.95, 0.9) * hit_flash * 0.8;
}
