extends RefCounted
## Photographic PBR texture sets (Poly Haven, CC0) in res://assets/textures/<set>_{diff,nor,arm}.jpg.
## arm = R ambient occlusion, G roughness, B metallic. Normals are OpenGL convention.
## Shaders declare <prefix>_alb / <prefix>_nor / <prefix>_arm samplers; apply() fills them.

static var _cache := {}


static func tex(file: String) -> Texture2D:
	if not _cache.has(file):
		_cache[file] = load("res://assets/textures/%s.jpg" % file)
	return _cache[file]


## Shared metal detail (coarse rust + plate roughness) for the unit/mech/robot shaders.
static func detail(m: ShaderMaterial) -> void:
	m.set_shader_parameter("rust_alb", tex("rust_coarse_01_diff"))
	m.set_shader_parameter("rust_nor", tex("rust_coarse_01_nor"))
	m.set_shader_parameter("plate_arm", tex("metal_plate_02_arm"))


static func apply(m: ShaderMaterial, prefix: String, set_name: String) -> void:
	m.set_shader_parameter(prefix + "_alb", tex(set_name + "_diff"))
	m.set_shader_parameter(prefix + "_nor", tex(set_name + "_nor"))
	m.set_shader_parameter(prefix + "_arm", tex(set_name + "_arm"))
