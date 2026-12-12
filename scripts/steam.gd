extends RefCounted
## Steampunk building kit shared by structures, the map and heroes: aged metal materials,
## procedural gears, pipes, boilers, chimneys and steam plumes.

const METAL_SHADER := preload("res://shaders/steam_metal.gdshader")
const SMOKE_SHADER := preload("res://shaders/smoke.gdshader")
const Tex := preload("res://scripts/tex.gd")

const BRASS := Color(0.78, 0.58, 0.28)
const COPPER := Color(0.72, 0.38, 0.22)
const IRON := Color(0.17, 0.16, 0.155)
const STEEL := Color(0.42, 0.42, 0.44)

static var _mats := {}
static var _gears := {}
static var _steam_mesh: QuadMesh


static func metal(col: Color, patina: float = 0.3, grime: float = 0.5, rivets: float = 0.0, rough: float = 0.38) -> ShaderMaterial:
	var key := "%s|%.2f|%.2f|%.2f|%.2f" % [col.to_html(false), patina, grime, rivets, rough]
	if _mats.has(key):
		return _mats[key]
	var m := ShaderMaterial.new()
	m.shader = METAL_SHADER
	m.set_shader_parameter("base_color", col)
	m.set_shader_parameter("patina", patina)
	m.set_shader_parameter("grime", grime)
	m.set_shader_parameter("rivets", rivets)
	m.set_shader_parameter("roughness", rough)
	m.set_shader_parameter("metallic", 0.85 if col != IRON else 0.6)
	# Saturated colours that aren't brass/copper hues are enamel paint (team panels, accents).
	var orange := col.h > 0.03 and col.h < 0.15
	if col.s > 0.4 and not orange:
		m.set_shader_parameter("paint", 1.0)
	Tex.apply(m, "plate", "metal_plate_02")
	m.set_shader_parameter("rust_alb", Tex.tex("rust_coarse_01_diff"))
	m.set_shader_parameter("rust_nor", Tex.tex("rust_coarse_01_nor"))
	_mats[key] = m
	return m


static func brass(rivets: float = 0.0) -> ShaderMaterial:
	return metal(BRASS, 0.3, 0.45, rivets)


static func copper(rivets: float = 0.0) -> ShaderMaterial:
	return metal(COPPER, 0.55, 0.45, rivets, 0.42)


static func iron(rivets: float = 0.0) -> ShaderMaterial:
	return metal(IRON, 0.0, 0.6, rivets, 0.62)


static func steel_mat() -> ShaderMaterial:
	return metal(STEEL, 0.0, 0.3, 0.0, 0.3)


static func wood() -> BaseMaterial3D:
	if _mats.has("wood"):
		return _mats["wood"]
	# Weathered planks (CC0 photo set) mapped triplanar so crates, barrels and carts get real grain.
	var m := ORMMaterial3D.new()
	m.albedo_texture = Tex.tex("weathered_planks_diff")
	m.albedo_color = Color(0.78, 0.66, 0.56)
	m.normal_enabled = true
	m.normal_texture = Tex.tex("weathered_planks_nor")
	m.orm_texture = Tex.tex("weathered_planks_arm")
	m.uv1_triplanar = true
	m.uv1_scale = Vector3(0.9, 0.9, 0.9)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_mats["wood"] = m
	return m


static func glow(col: Color, energy: float = 2.5) -> StandardMaterial3D:
	var key := "glow|%s|%.1f" % [col.to_html(false), energy]
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = col.darkened(0.3)
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = energy
	m.roughness = 0.2
	_mats[key] = m
	return m


## Gear with its axle along local Y.
static func gear_mesh(radius: float, thickness: float, teeth: int) -> ArrayMesh:
	var key := "%.2f|%.2f|%d" % [radius, thickness, teeth]
	if _gears.has(key):
		return _gears[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var disk := CylinderMesh.new()
	disk.top_radius = radius
	disk.bottom_radius = radius
	disk.height = thickness
	disk.radial_segments = maxi(16, teeth * 2)
	disk.rings = 1
	st.append_from(disk, 0, Transform3D.IDENTITY)
	var hub := CylinderMesh.new()
	hub.top_radius = radius * 0.28
	hub.bottom_radius = radius * 0.28
	hub.height = thickness * 1.8
	hub.radial_segments = 12
	st.append_from(hub, 0, Transform3D.IDENTITY)
	var tooth := BoxMesh.new()
	tooth.size = Vector3(radius * 0.22, thickness, radius * 0.24)
	for i in teeth:
		var a := TAU * i / teeth
		var t := Transform3D(Basis(Vector3.UP, a), Vector3(sin(a), 0, cos(a)) * radius * 1.08)
		st.append_from(tooth, 0, t)
	# Spokes cut-outs faked with four dark bars.
	var spoke := BoxMesh.new()
	spoke.size = Vector3(radius * 1.5, thickness * 1.2, radius * 0.12)
	for i in 2:
		st.append_from(spoke, 0, Transform3D(Basis(Vector3.UP, PI * 0.5 * i), Vector3.ZERO))
	st.generate_normals()
	var mesh := st.commit()
	_gears[key] = mesh
	return mesh


## A spinning gear node. Name starts with "Spin" so owners can rotate it about its local Y.
static func gear(parent: Node3D, pos: Vector3, axis_rot: Vector3, radius: float, mat: Material, teeth: int = 12) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = gear_mesh(radius, radius * 0.22, teeth)
	mi.material_override = mat
	mi.position = pos
	mi.rotation = axis_rot
	mi.name = "SpinGear%d" % randi()
	parent.add_child(mi)
	return mi


static func cyl(parent: Node3D, r: float, h: float, pos: Vector3, mat: Material, segs: int = 20, r_top: float = -1.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = r if r_top < 0 else r_top
	c.bottom_radius = r
	c.height = h
	c.radial_segments = segs
	c.rings = 1
	mi.mesh = c
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi


static func box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mi.mesh = b
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi


static func sphere(parent: Node3D, r: float, pos: Vector3, mat: Material, squash: float = 1.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = 24
	s.rings = 12
	mi.mesh = s
	mi.material_override = mat
	mi.position = pos
	mi.scale = Vector3(1, squash, 1)
	parent.add_child(mi)
	return mi


static func band(parent: Node3D, r: float, pos: Vector3, mat: Material, thick: float = 0.16) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var t := TorusMesh.new()
	t.inner_radius = r - thick * 0.5
	t.outer_radius = r + thick * 0.5
	t.rings = 32
	t.ring_segments = 8
	mi.mesh = t
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi


## Chimney stack with a flared brass cap and a steam plume at the top.
static func chimney(parent: Node3D, pos: Vector3, h: float, r: float, steam_amount: float = 1.0) -> Node3D:
	var root := Node3D.new()
	root.position = pos
	parent.add_child(root)
	cyl(root, r, h, Vector3(0, h * 0.5, 0), iron(0.6), 12)
	cyl(root, r * 1.35, h * 0.12, Vector3(0, h, 0), brass(), 12, r * 1.6)
	band(root, r * 1.05, Vector3(0, h * 0.35, 0), copper(), r * 0.25)
	if steam_amount > 0.0:
		steam(root, Vector3(0, h + 0.3, 0), steam_amount, r)
	return root


static func steam(parent: Node3D, pos: Vector3, amount: float = 1.0, width: float = 0.4, sideways: Vector3 = Vector3.ZERO) -> GPUParticles3D:
	if _steam_mesh == null:
		_steam_mesh = QuadMesh.new()
		_steam_mesh.size = Vector2(2.2, 2.2)
		var m := ShaderMaterial.new()
		m.shader = SMOKE_SHADER
		_steam_mesh.material = m
	var p := GPUParticles3D.new()
	p.amount = int(14 * amount)
	p.lifetime = 3.2
	p.preprocess = 3.0
	p.draw_pass_1 = _steam_mesh
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = width
	pm.direction = (Vector3.UP + sideways).normalized()
	pm.spread = 14.0
	pm.initial_velocity_min = 2.0 * amount
	pm.initial_velocity_max = 3.6 * amount
	pm.gravity = Vector3(0.6, 0.8, 0.25)
	pm.damping_min = 0.8
	pm.damping_max = 1.4
	pm.scale_min = 0.5
	pm.scale_max = 0.9
	var sc := Curve.new()
	sc.add_point(Vector2(0, 0.35))
	sc.add_point(Vector2(1, 2.6))
	var sct := CurveTexture.new()
	sct.curve = sc
	pm.scale_curve = sct
	var g := Gradient.new()
	g.set_color(0, Color(0.95, 0.93, 0.9, 0.0))
	g.add_point(0.1, Color(0.92, 0.9, 0.86, 0.5))
	g.add_point(0.5, Color(0.82, 0.8, 0.78, 0.22))
	g.set_color(g.get_point_count() - 1, Color(0.75, 0.74, 0.72, 0.0))
	var gt := GradientTexture1D.new()
	gt.gradient = g
	pm.color_ramp = gt
	p.process_material = pm
	p.position = pos
	p.visibility_aabb = AABB(Vector3(-12, -2, -12), Vector3(24, 24, 24))
	parent.add_child(p)
	return p


## Horizontal pipe between two points (world-space y kept), with flanges every few metres.
static func pipe(parent: Node3D, a: Vector3, b: Vector3, r: float, mat: Material, flange_mat: Material) -> void:
	var d := b - a
	var length := d.length()
	if length < 0.1:
		return
	var mid := (a + b) * 0.5
	var mi := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = r
	c.bottom_radius = r
	c.height = length
	c.radial_segments = 12
	c.rings = 1
	mi.mesh = c
	mi.material_override = mat
	parent.add_child(mi)
	mi.global_position = mid
	mi.global_basis = Basis.looking_at(d.normalized(), Vector3.UP if absf(d.normalized().y) < 0.95 else Vector3.RIGHT) * Basis(Vector3.RIGHT, PI * 0.5)
	var n := int(length / 3.0)
	for i in range(1, n):
		var f := MeshInstance3D.new()
		var fc := CylinderMesh.new()
		fc.top_radius = r * 1.35
		fc.bottom_radius = r * 1.35
		fc.height = r * 0.5
		fc.radial_segments = 12
		f.mesh = fc
		f.material_override = flange_mat
		parent.add_child(f)
		f.global_position = a + d * (float(i) / n)
		f.global_basis = mi.global_basis
