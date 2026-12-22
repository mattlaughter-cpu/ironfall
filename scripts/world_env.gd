extends RefCounted
## Lighting + post: golden-sepia dusk over a steam city (coal haze, amber gaslight).
## Lanes and ruins have to read in a MOBA — fill light and a lifted shadow floor so
## the map is dusk, not a black void. Gas lamps / fires still carry the highlights.
## Authored values are the look at brightness 70 (F1 settings). apply_brightness() scales them.

const DEFAULT_BRIGHTNESS := 70.0
const BASE_EXPOSURE := 1.32
const BASE_AMBIENT := 0.58
const BASE_SUN := 0.50
const BASE_MOON := 0.32
# Ambient lift for the cheap tiers: they trade shadows/effects for frame rate,
# so the fill light has to carry readability on its own.
const LOW_AMBIENT_MUL := 1.35
# Polaris / older AMD: volumetric fog + SSIL around a locked follow camera
# (hero omnis + lamps in one cluster) goes black. NVIDIA keeps the dusk haze.
const AMD_AMBIENT_MUL := 1.2
const QUALITY_LEVELS := ["auto", "low", "medium", "high", "ultra"]
## Ambient multiplier set by apply_quality(); apply_brightness() scales with it.
static var _ambient_mul := 1.0


static func is_amd() -> bool:
	var s := (RenderingServer.get_video_adapter_vendor() + " " + RenderingServer.get_video_adapter_name()).to_lower()
	return s.contains("amd") or s.contains("ati") or s.contains("radeon") or s.contains("advanced micro")

static func build(parent: Node) -> DirectionalLight3D:
	var we := WorldEnvironment.new()
	we.name = "WorldEnvironment"
	var env := Environment.new()
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.05, 0.055, 0.08)
	sm.sky_horizon_color = Color(0.38, 0.26, 0.16)
	sm.ground_bottom_color = Color(0.06, 0.055, 0.05)
	sm.ground_horizon_color = Color(0.42, 0.28, 0.16)
	sm.sun_angle_max = 24.0
	sm.sky_energy_multiplier = 0.62
	sky.sky_material = sm
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_color = Color(0.62, 0.54, 0.44)
	env.ambient_light_energy = BASE_AMBIENT
	env.ambient_light_sky_contribution = 0.42
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = BASE_EXPOSURE
	env.tonemap_white = 6.0
	env.ssao_enabled = true
	env.ssao_radius = 1.4
	env.ssao_intensity = 1.25
	env.ssao_power = 1.2
	env.ssil_enabled = true
	env.ssil_radius = 4.0
	env.ssil_intensity = 0.85
	env.ssil_sharpness = 0.4
	env.glow_enabled = true
	env.glow_intensity = 0.75
	env.glow_strength = 0.9
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 0.9
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	env.set_glow_level(2, 0.9)
	env.set_glow_level(3, 0.7)
	env.set_glow_level(4, 0.4)
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.0045
	env.volumetric_fog_albedo = Color(0.34, 0.31, 0.28)
	env.volumetric_fog_emission = Color(0.04, 0.035, 0.03)
	env.volumetric_fog_emission_energy = 1.35
	env.volumetric_fog_anisotropy = 0.4
	env.volumetric_fog_length = 120.0
	env.volumetric_fog_sky_affect = 0.3
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.02
	env.adjustment_saturation = 0.98
	# Split-tone grade: lifted slate shadows so cobbles read, warm gaslit highlights.
	# A 1D colour correction texture remaps each channel separately.
	var g := Gradient.new()
	g.set_offset(0, 0.0)
	g.set_color(0, Color(0.038, 0.036, 0.042))
	g.set_offset(1, 1.0)
	g.set_color(1, Color(1.0, 0.985, 0.94))
	g.add_point(0.18, Color(0.24, 0.232, 0.228))
	g.add_point(0.45, Color(0.48, 0.465, 0.44))
	g.add_point(0.75, Color(0.78, 0.755, 0.71))
	var gt := GradientTexture1D.new()
	gt.gradient = g
	gt.width = 256
	env.adjustment_color_correction = gt
	# Wet setts, puddles and the canal pick up lamp reflections.
	env.ssr_enabled = true
	env.ssr_max_steps = 56
	env.ssr_fade_in = 0.15
	env.ssr_fade_out = 2.0
	env.ssr_depth_tolerance = 0.4
	we.environment = env
	parent.add_child(we)

	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.light_color = Color(1.0, 0.74, 0.48)
	sun.light_energy = BASE_SUN
	sun.rotation_degrees = Vector3(-38, -30, 0)
	sun.shadow_enabled = true
	sun.shadow_bias = 0.04
	sun.shadow_normal_bias = 1.2
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 140.0
	sun.light_angular_distance = 1.2
	parent.add_child(sun)
	# Cool moonlight from the opposite side so shadowed streets stay readable.
	var moon := DirectionalLight3D.new()
	moon.name = "Moon"
	moon.light_color = Color(0.62, 0.72, 0.92)
	moon.light_energy = BASE_MOON
	moon.rotation_degrees = Vector3(-55, 150, 0)
	moon.shadow_enabled = false
	moon.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	parent.add_child(moon)
	# Apply the saved graphics tier (F1 settings) so the first frame already matches it.
	apply_quality(parent, _saved_quality())
	return sun


# ---------------------------------------------------------------------------------------------
# Graphics quality tiers
# ---------------------------------------------------------------------------------------------

## Quality the player picked in the F1 menu (same cfg controls_menu.gd writes).
static func _saved_quality() -> String:
	var cf := ConfigFile.new()
	if cf.load("user://ironfall_settings.cfg") != OK:
		return "auto"
	return str(cf.get_value("settings", "quality", "auto"))


## Pick a sensible tier for "auto" from the GPU name:
## Intel integrated -> low, AMD -> medium (Polaris blackout workaround),
## NVIDIA RTX -> ultra, anything else discrete -> high.
static func detect_tier() -> String:
	var s := (RenderingServer.get_video_adapter_vendor() + " " + RenderingServer.get_video_adapter_name()).to_lower()
	if s.contains("intel"):
		return "low"
	if is_amd():
		return amd_tier(s)
	if s.contains("nvidia") or s.contains("geforce"):
		return "ultra" if s.contains("rtx") else "high"
	return "high"


## Only Polaris (RX 400/500, three-digit names) blacks out with the heavy effects. RDNA2 and
## newer (RX 6000-9000) get everything; anything else AMD gets the plain "high" tier.
static func amd_tier(gpu: String) -> String:
	var old := RegEx.create_from_string("polaris|rx ?[45][5-9]0(?!\\d)")
	if old.search(gpu) != null:
		return "medium"
	var modern := RegEx.create_from_string("rx ?[6-9]\\d{3}")
	return "ultra" if modern.search(gpu) != null else "high"


## One source of truth for every render-cost knob: post effects, sun shadows,
## MSAA, anisotropy and 3D render scale. Live-swappable; called at build and
## whenever the F1 settings change.
static func apply_quality(root: Node, quality: String) -> void:
	var tier := detect_tier() if quality == "auto" else quality
	if tier not in QUALITY_LEVELS:
		tier = "high"
	print("Ironfall: quality ", tier, " (", quality, ", ", RenderingServer.get_video_adapter_name(), ")")
	var we = root.get_node_or_null("WorldEnvironment")
	var env: Environment = we.environment if we else null
	var sun = root.get_node_or_null("Sun")
	var vp := root.get_viewport()
	_ambient_mul = 1.0
	if env:
		# Restore the authored values first so switching tiers is idempotent.
		env.ssao_enabled = true
		env.ssao_intensity = 1.25
		env.ssao_power = 1.2
		env.ssil_enabled = true
		env.ssr_enabled = true
		env.glow_enabled = true
		env.glow_intensity = 0.75
		env.volumetric_fog_enabled = true
		env.ambient_light_energy = BASE_AMBIENT
	match tier:
		"low":
			if env:
				env.ssao_enabled = false
				env.ssil_enabled = false
				env.ssr_enabled = false
				env.glow_enabled = false
				env.volumetric_fog_enabled = false
				_ambient_mul = LOW_AMBIENT_MUL
				env.ambient_light_energy = BASE_AMBIENT * _ambient_mul
			if sun:
				sun.shadow_enabled = false
			if vp:
				vp.msaa_3d = Viewport.MSAA_DISABLED
				vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
				vp.scaling_3d_scale = 0.75
				vp.anisotropic_filtering_level = Viewport.ANISOTROPY_DISABLED
		"medium":
			if env:
				env.ssil_enabled = false
				env.ssr_enabled = false
				env.volumetric_fog_enabled = false
				env.ssao_intensity = 0.65
				env.ssao_power = 1.0
				env.glow_intensity = 0.45
				_ambient_mul = AMD_AMBIENT_MUL
				env.ambient_light_energy = BASE_AMBIENT * _ambient_mul
			if sun:
				sun.shadow_enabled = true
				sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
				sun.directional_shadow_max_distance = 90.0
			if vp:
				vp.msaa_3d = Viewport.MSAA_DISABLED
				vp.scaling_3d_scale = 1.0
				vp.anisotropic_filtering_level = Viewport.ANISOTROPY_2X
		"high":
			if sun:
				sun.shadow_enabled = true
				sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
				sun.directional_shadow_max_distance = 140.0
			if vp:
				vp.msaa_3d = Viewport.MSAA_2X
				vp.scaling_3d_scale = 1.0
				vp.anisotropic_filtering_level = Viewport.ANISOTROPY_4X
		"ultra":
			if sun:
				sun.shadow_enabled = true
				sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
				sun.directional_shadow_max_distance = 140.0
			if vp:
				vp.msaa_3d = Viewport.MSAA_4X
				vp.scaling_3d_scale = 1.0
				vp.anisotropic_filtering_level = Viewport.ANISOTROPY_16X
	if vp:
		# FXAA is cheap and keeps edges readable when MSAA is off; every tier gets it.
		vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA


## 70 = authored dusk. 50 a bit cave-like, 100 brighter than the last pass.
static func apply_brightness(root: Node, pct: float) -> void:
	var k := clampf(float(pct) / DEFAULT_BRIGHTNESS, 0.5, 1.45)
	var we = root.get_node_or_null("WorldEnvironment")
	if we and we.environment:
		we.environment.tonemap_exposure = BASE_EXPOSURE * k
		we.environment.ambient_light_energy = BASE_AMBIENT * _ambient_mul * k
	var sun = root.get_node_or_null("Sun")
	if sun:
		sun.light_energy = BASE_SUN * k
	var moon = root.get_node_or_null("Moon")
	if moon:
		moon.light_energy = BASE_MOON * k
