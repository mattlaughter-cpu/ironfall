shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix, shadows_disabled;
// Target marker painted on the ground: a toothed brass-red gear ring that turns slowly, an inner
// ring with four inward-pointing clamps that turn the other way, and a dark edge so it reads on
// any surface. `pop` (1 -> 0) zooms it in when a new target is picked.

uniform vec3 color : source_color = vec3(1.0, 0.32, 0.12);
uniform vec3 brass : source_color = vec3(1.0, 0.78, 0.35);
uniform float pop = 0.0;
uniform float strength = 1.0;
uniform float teeth = 16.0;

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;          // -1..1
	p *= 1.0 + pop * 0.6;
	float r = length(p);
	float a = atan(p.y, p.x);
	float spin = TIME * 0.6;       // clamps
	float g = -TIME * 0.35;        // gear
	// Gear band with square-ish teeth on the outside.
	float tooth = smoothstep(-0.25, 0.25, sin((a - g) * teeth));
	float outer = 0.84 + 0.1 * tooth;
	float aa = fwidth(r) * 1.5;
	float band = smoothstep(0.66 - aa, 0.66, r) * (1.0 - smoothstep(outer - aa, outer, r));
	// Bolt holes in the band.
	float seg = (fract((a - g) * 8.0 / 6.2831853) - 0.5) * 6.2831853 / 8.0 * r;   // arc distance to hole centre
	float hole = (1.0 - smoothstep(0.035, 0.05, length(vec2(seg, r - 0.75)))) * band;
	// Inner thin brass ring + four clamps turning the other way.
	float inner = smoothstep(0.035, 0.0, abs(r - 0.56) - 0.012);
	float ca = abs(fract((a - spin) * 4.0 / 6.2831853 + 0.5) - 0.5);   // 0 at each clamp centre
	float clamp_ = (1.0 - smoothstep(0.06, 0.08, ca - (0.62 - r) * 0.35)) * smoothstep(0.42, 0.44, r) * (1.0 - smoothstep(0.56, 0.58, r));
	// Dark rim outside the teeth and inside the band for contrast.
	float edge = smoothstep(outer + 0.07, outer, r) * (1.0 - band) * step(0.6, r);
	float pulse = 0.85 + 0.15 * sin(TIME * 5.0);
	vec3 c = color * 1.6 * pulse;
	c = mix(c, color * 0.25, hole);
	c = mix(c, brass * 1.4, max(inner, clamp_));
	float alpha = max(band * (1.0 - hole * 0.7), max(inner, clamp_) * 0.95);
	vec3 col = mix(vec3(0.02), c, step(0.001, alpha));
	alpha = max(alpha, edge * 0.55);
	ALBEDO = col;
	ALPHA = alpha * strength * (1.0 - pop * 0.6);
}
