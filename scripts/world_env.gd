extends RefCounted
## Lighting + post: golden-sepia dusk over a steam city (coal haze, amber gaslight). Low sun,
## neutral moon fill,
## dark sky; gas lamps, fires and jungle lanterns carry most of the light.

static func build(parent: Node) -> DirectionalLight3D:
	var we := WorldEnvironment.new()
	we.name = "WorldEnvironment"
	var env := Environment.new()
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.09, 0.07, 0.06)
	sm.sky_horizon_color = Color(0.62, 0.4, 0.18)
	sm.ground_bottom_color = Color(0.03, 0.03, 0.035)
	sm.ground_horizon_color = Color(0.34, 0.22, 0.12)
	sm.sun_angle_max = 20.0
	sm.sky_energy_multiplier = 0.8
	sky.sky_material = sm
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.75
	env.ambient_light_sky_contribution = 0.85
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.2
	env.tonemap_white = 6.0
	env.ssao_enabled = true
	env.ssao_radius = 1.6
	env.ssao_intensity = 2.2
	env.ssao_power = 1.4
	env.ssil_enabled = true
	env.ssil_radius = 4.0
	env.ssil_intensity = 1.1
	env.ssil_sharpness = 0.4
	env.glow_enabled = true
	env.glow_intensity = 0.9
	env.glow_strength = 1.0
	env.glow_bloom = 0.05
	env.glow_hdr_threshold = 0.85
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	env.set_glow_level(2, 1.0)
	env.set_glow_level(3, 0.8)
	env.set_glow_level(4, 0.5)
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.006
	env.volumetric_fog_albedo = Color(0.72, 0.58, 0.4)
	env.volumetric_fog_emission = Color(0.03, 0.02, 0.01)
	env.volumetric_fog_emission_energy = 1.0
	env.volumetric_fog_anisotropy = 0.5
	env.volumetric_fog_length = 120.0
	env.volumetric_fog_sky_affect = 0.4
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.1
	env.adjustment_saturation = 0.82
	we.environment = env
	parent.add_child(we)

	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.light_color = Color(1.0, 0.64, 0.32)
	sun.light_energy = 0.8
	sun.rotation_degrees = Vector3(-24, -30, 0)
	sun.shadow_enabled = true
	sun.shadow_bias = 0.04
	sun.shadow_normal_bias = 1.2
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 140.0
	sun.light_angular_distance = 0.8
	parent.add_child(sun)
	# Cool moonlight from the opposite side so shadowed streets stay readable.
	var moon := DirectionalLight3D.new()
	moon.name = "Moon"
	moon.light_color = Color(0.7, 0.66, 0.62)
	moon.light_energy = 0.6
	moon.rotation_degrees = Vector3(-60, 150, 0)
	moon.shadow_enabled = false
	moon.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	parent.add_child(moon)
	return sun
