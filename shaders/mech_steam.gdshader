shader_type spatial;
// Steampunk mech skin for the Quaternius atlases (green paint / grey metal / orange trim / rust).
// Each platform passes its own palette so the four frames read as different machines:
//   green paint  -> team enamel (amount per platform; else bare light metal)
//   light grey   -> light_metal, mid grey -> mid_metal, dark -> dark_metal
//   orange trim  -> trim (optionally glowing)

#include "res://shaders/noise.gdshaderinc"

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

varying vec3 lpos;

void vertex() {
	lpos = VERTEX;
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

	float hammer = vnoise(UV * 400.0) * 0.5 + vnoise(UV * 90.0) * 0.5;
	vec3 metal = mix(dark_metal, mid_metal, smoothstep(0.15, 0.4, v));
	float lightness = smoothstep(0.5, 0.75, v);
	metal = mix(metal, light_metal, lightness);
	metal *= 0.88 + hammer * 0.2;

	vec3 paint = enamel * (0.55 + v * 0.75);
	vec3 panel_metal = light_metal * (0.6 + v * 0.5);
	vec3 painted = mix(panel_metal, paint, enamel_amount);
	vec3 trimc = trim * (0.7 + v * 0.4);
	vec3 rustc = c * vec3(0.9, 0.75, 0.6);

	vec3 col = metal * grey + painted * green + trimc * orange + rustc * rust;
	float pat = smoothstep(0.68, 0.8, fbm(UV * 18.0 + lpos.xz * 0.02)) * (grey * lightness + orange + green * (1.0 - enamel_amount)) * patina;
	col = mix(col, vec3(0.24, 0.44, 0.38), pat * 0.6);
	// Brushed grain, edge grime and cavity shade so panels don't read as flat colour.
	float grain = 0.5 + 0.5 * sin(lpos.y * 640.0 + vnoise(UV * 220.0) * 8.0);
	float cavity = fbm(lpos.xz * 3.0 + UV * 8.0);
	float grime = smoothstep(0.62, 0.92, fbm(UV * 46.0 + lpos.xy * 0.4));
	col *= 0.9 + 0.12 * grain;
	col *= mix(1.0, 0.72, smoothstep(0.45, 0.8, cavity) * 0.55);
	col = mix(col, col * vec3(0.55, 0.5, 0.42), grime * (0.25 + rust));
	ALBEDO = col;
	float bare = grey * lightness + green * (1.0 - enamel_amount);
	METALLIC = clamp(bare * light_metallic + grey * (1.0 - lightness) * 0.55 + orange * 0.85 + green * enamel_amount * 0.25 - pat * 0.6, 0.0, 1.0);
	ROUGHNESS = clamp(mix(0.42, 0.22, bare) + green * enamel_amount * 0.08 + rust * 0.35 + (1.0 - grain) * 0.08 + pat * 0.25 + grime * 0.15, 0.08, 1.0);
	SPECULAR = mix(0.5, 0.85, bare);
	RIM = 0.3;
	RIM_TINT = 0.7;
	EMISSION = team_glow * orange * (0.2 + trim_glow) + vec3(1.0, 0.95, 0.9) * hit_flash * 0.8;
}
