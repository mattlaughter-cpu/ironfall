extends RefCounted
## Platform identity: per-frame metal palette for the mech skin, and bolt-on parts that ride the
## skeleton (pauldrons, smokestacks, blades, mortar, tesla coil...). Parts are top_level children of
## the hero and follow a bone's position plus the hero's facing every frame (see hero.update_parts).
##
## Part units: 1 unit = 1 m at model scale 0.6 (hero.update_parts rescales by spec.scale / 0.6).
## Every part's static meshes are merged into one MeshInstance per part (one surface per shared
## material) so the detailed kits stay cheap; only nodes listed in an entry's "anim" stay separate.
##
## Entry keys: node, bone, offset, basis, [spin] (legacy: spins about local Y),
##   [anim]: Array of {node, t, ...} animated by hero.update_parts:
##     t="spin"    axis, speed              continuous rotation
##     t="piston"  axis, amp, speed, ph     position = base + axis * sin()
##     t="throb"   amp, speed, ph           uniform scale pulse
##     t="flicker" amp, speed               jittery scale (pilot flames)
##     t="flap"    axis, amp, speed, ph     rotation = base + axis * sin()
##   [arcs, arc_tip, arc_to, arc_reach]: flickering electric arcs (see update_parts).

const D = preload("res://scripts/data.gd")
const Steam = preload("res://scripts/steam.gd")

const PALETTES := {
	# Assault: blackened iron hull, brass trim, heavy team enamel.
	"assault": {"light": Color(0.42, 0.41, 0.4), "mid": Color(0.17, 0.16, 0.155), "dark": Color(0.05, 0.048, 0.045), "trim": Color(0.82, 0.62, 0.3), "enamel_amount": 1.0, "trim_glow": 0.0, "metallic": 0.7, "patina": 0.2, "plates": 0.35, "soot": 0.9},
	# Skirmish: bright copper body, thin team stripes, verdigris.
	"skirmish": {"light": Color(0.8, 0.45, 0.25), "mid": Color(0.4, 0.21, 0.12), "dark": Color(0.08, 0.06, 0.05), "trim": Color(0.85, 0.66, 0.32), "enamel_amount": 0.35, "trim_glow": 0.0, "metallic": 0.92, "patina": 0.8, "plates": 0.25, "soot": 0.6},
	# Artillery: polished brass, team enamel plates, copper trim.
	"artillery": {"light": Color(0.86, 0.66, 0.32), "mid": Color(0.45, 0.33, 0.17), "dark": Color(0.09, 0.08, 0.06), "trim": Color(0.7, 0.36, 0.2), "enamel_amount": 0.85, "trim_glow": 0.0, "metallic": 0.92, "patina": 0.4, "plates": 0.35, "soot": 0.7},
	# Reactor: pale steel and gunmetal, glowing team-coloured conduits.
	"reactor": {"light": Color(0.66, 0.68, 0.7), "mid": Color(0.24, 0.25, 0.27), "dark": Color(0.06, 0.06, 0.07), "trim": Color(0.3, 0.3, 0.32), "enamel_amount": 0.3, "trim_glow": 2.2, "metallic": 0.95, "patina": 0.1, "plates": 0.2, "soot": 0.5},
	# Crawler: soot-streaked gunmetal, riveted brass, heavy team enamel, lots of patina.
	"crawler": {"light": Color(0.5, 0.48, 0.42), "mid": Color(0.2, 0.19, 0.16), "dark": Color(0.05, 0.045, 0.04), "trim": Color(0.8, 0.6, 0.28), "enamel_amount": 0.9, "trim_glow": 0.0, "metallic": 0.6, "patina": 0.55, "plates": 0.4, "soot": 1.0},
	# Dozer: near-black iron, hazard-amber blade edge, heavy soot.
	"dozer": {"light": Color(0.34, 0.33, 0.3), "mid": Color(0.12, 0.11, 0.1), "dark": Color(0.03, 0.028, 0.025), "trim": Color(0.95, 0.62, 0.16), "enamel_amount": 0.75, "trim_glow": 0.4, "metallic": 0.55, "patina": 0.35, "plates": 0.5, "soot": 1.1},
	# Gyro: ivory lacquer and polished brass, like a gentleman's airship.
	"aero": {"light": Color(0.88, 0.82, 0.68), "mid": Color(0.5, 0.38, 0.22), "dark": Color(0.12, 0.08, 0.05), "trim": Color(0.9, 0.7, 0.35), "enamel_amount": 0.55, "trim_glow": 0.0, "metallic": 0.75, "patina": 0.15, "plates": 0.3, "soot": 0.2},
	# Marksman automaton (humanoid rig skins itself; kept for completeness).
	"marksman": {"light": Color(0.74, 0.55, 0.28), "mid": Color(0.3, 0.22, 0.12), "dark": Color(0.06, 0.05, 0.04), "trim": Color(0.9, 0.7, 0.35), "enamel_amount": 0.4, "trim_glow": 0.0, "metallic": 0.9, "patina": 0.2, "plates": 0.3, "soot": 0.5},
	# Tracker: dark gunmetal hunting livery with oxidised bronze and a hot amber trim.
	"tracker": {"light": Color(0.36, 0.38, 0.34), "mid": Color(0.14, 0.15, 0.13), "dark": Color(0.035, 0.035, 0.03), "trim": Color(0.95, 0.55, 0.2), "enamel_amount": 0.6, "trim_glow": 1.2, "metallic": 0.8, "patina": 0.45, "plates": 0.3, "soot": 0.85},
	# Sentinel: deep navy and pale steel with a cool shield-blue trim.
	"sentinel": {"light": Color(0.72, 0.76, 0.82), "mid": Color(0.14, 0.22, 0.4), "dark": Color(0.04, 0.05, 0.08), "trim": Color(0.35, 0.75, 1.0), "enamel_amount": 0.5, "trim_glow": 1.0, "metallic": 0.75, "patina": 0.1, "plates": 0.3, "soot": 0.3},
	# Clinic: boiled linen and polished brass, with glowing green-glass reservoirs.
	"clinic": {"light": Color(0.9, 0.88, 0.8), "mid": Color(0.55, 0.5, 0.38), "dark": Color(0.12, 0.1, 0.08), "trim": Color(0.45, 0.75, 0.5), "enamel_amount": 0.7, "trim_glow": 0.6, "metallic": 0.45, "patina": 0.1, "plates": 0.2, "soot": 0.35},
	# Bulwark: near-black iron, thick, barely any shine.
	"bulwark": {"light": Color(0.32, 0.33, 0.34), "mid": Color(0.12, 0.12, 0.13), "dark": Color(0.03, 0.03, 0.032), "trim": Color(0.72, 0.58, 0.28), "enamel_amount": 0.85, "trim_glow": 0.0, "metallic": 0.55, "patina": 0.25, "plates": 0.45, "soot": 0.8},
	# Foundry: heat-stained iron and a live ember trim.
	# Cryo: frosted white-blue enamel, slate iron, glacial cyan trim.
	"cryo": {"light": Color(0.8, 0.88, 0.95), "mid": Color(0.28, 0.36, 0.46), "dark": Color(0.05, 0.07, 0.1), "trim": Color(0.35, 0.85, 1.0), "enamel_amount": 0.35, "trim_glow": 2.0, "metallic": 0.8, "patina": 0.05, "plates": 0.25, "soot": 0.1},
	"foundry": {"light": Color(0.55, 0.32, 0.18), "mid": Color(0.22, 0.12, 0.08), "dark": Color(0.05, 0.03, 0.02), "trim": Color(1.0, 0.45, 0.12), "enamel_amount": 0.4, "trim_glow": 1.6, "metallic": 0.7, "patina": 0.35, "plates": 0.25, "soot": 1.0},
	# Gunner: olive-drab war paint over gunmetal, brass fittings and hot red warning trim.
	"gunner": {"light": Color(0.42, 0.44, 0.3), "mid": Color(0.17, 0.18, 0.12), "dark": Color(0.04, 0.04, 0.03), "trim": Color(1.0, 0.25, 0.12), "enamel_amount": 0.7, "trim_glow": 1.4, "metallic": 0.65, "patina": 0.3, "plates": 0.45, "soot": 0.9},
	# Engineer: workshop yellow enamel, oily iron, copper and a welder-blue trim.
	"engineer": {"light": Color(0.78, 0.6, 0.2), "mid": Color(0.3, 0.24, 0.12), "dark": Color(0.06, 0.05, 0.03), "trim": Color(0.45, 0.75, 1.0), "enamel_amount": 0.55, "trim_glow": 1.2, "metallic": 0.6, "patina": 0.4, "plates": 0.35, "soot": 0.7},
	# Clockwork: polished brass and walnut lacquer with a warm gold glow.
	# Forge: soot-black iron, heat-blued steel and a live orange glow on the hammer face.
	"forge": {"light": Color(0.4, 0.37, 0.34), "mid": Color(0.15, 0.13, 0.12), "dark": Color(0.035, 0.03, 0.028), "trim": Color(1.0, 0.5, 0.14), "enamel_amount": 0.8, "trim_glow": 1.0, "metallic": 0.6, "patina": 0.3, "plates": 0.5, "soot": 1.1},
	# Leyden: soot iron with a blue-white arc glow.
	"coil": {"light": Color(0.45, 0.5, 0.6), "mid": Color(0.12, 0.13, 0.16), "dark": Color(0.03, 0.03, 0.04), "trim": Color(0.6, 0.8, 1.0), "enamel_amount": 0.4, "trim_glow": 2.2, "metallic": 0.8, "patina": 0.2, "plates": 0.4, "soot": 0.6},
	# Orrery: lead and indigo with a violet gravity glow.
	"mantlet": {"light": Color(0.4, 0.38, 0.5), "mid": Color(0.13, 0.1, 0.16), "dark": Color(0.03, 0.02, 0.04), "trim": Color(0.7, 0.5, 1.0), "enamel_amount": 0.6, "trim_glow": 1.6, "metallic": 0.7, "patina": 0.25, "plates": 0.6, "soot": 0.5},
	# Censer: tarnished brass and a sickly green glow.
	"hex": {"light": Color(0.5, 0.45, 0.3), "mid": Color(0.16, 0.13, 0.08), "dark": Color(0.04, 0.03, 0.02), "trim": Color(0.6, 1.0, 0.5), "enamel_amount": 0.45, "trim_glow": 1.8, "metallic": 0.75, "patina": 0.4, "plates": 0.4, "soot": 0.7},
	# Rocket: soot iron, brass bells and a live orange exhaust glow.
	"lark": {"light": Color(0.4, 0.38, 0.36), "mid": Color(0.14, 0.12, 0.1), "dark": Color(0.03, 0.028, 0.025), "trim": Color(1.0, 0.45, 0.12), "enamel_amount": 0.5, "trim_glow": 1.6, "metallic": 0.7, "patina": 0.2, "plates": 0.4, "soot": 0.8},
	"clockwork": {"light": Color(0.82, 0.62, 0.3), "mid": Color(0.32, 0.18, 0.1), "dark": Color(0.07, 0.04, 0.02), "trim": Color(1.0, 0.8, 0.35), "enamel_amount": 0.35, "trim_glow": 1.8, "metallic": 0.95, "patina": 0.15, "plates": 0.2, "soot": 0.2},
}


static func apply_palette(mat: ShaderMaterial, frame: String, team: int) -> void:
	var p: Dictionary = PALETTES[frame]
	mat.set_shader_parameter("light_metal", p.light)
	mat.set_shader_parameter("mid_metal", p.mid)
	mat.set_shader_parameter("dark_metal", p.dark)
	mat.set_shader_parameter("trim", D.TEAM_COLORS[team] if frame == "reactor" else p.trim)
	mat.set_shader_parameter("enamel_amount", p.enamel_amount)
	mat.set_shader_parameter("trim_glow", p.trim_glow)
	mat.set_shader_parameter("light_metallic", p.metallic)
	mat.set_shader_parameter("patina", p.patina)
	mat.set_shader_parameter("team_plates", p.get("plates", 0.3))
	mat.set_shader_parameter("soot", p.get("soot", 0.75))


# --- Rest-pose bake ----------------------------------------------------------------------------

static var _rest_cache := {}

## Copy of a skinned mesh with its bind-pose position (+ height 0..1 along the mesh's up axis) in
## CUSTOM0 and bind-pose normal in CUSTOM1, so the skin shaders can pin plating/rivets/soot to the
## plates instead of letting them swim as the limbs animate. Cached per source mesh.
static func rest_mesh(src: Mesh, up_axis: int = 2) -> Mesh:
	if src == null or not (src is ArrayMesh):
		return src
	var key := src.get_instance_id()
	if _rest_cache.has(key):
		return _rest_cache[key]
	var am := src as ArrayMesh
	if am.get_blend_shape_count() > 0:
		_rest_cache[key] = src
		return src
	var box := am.get_aabb()
	var lo: float = box.position[up_axis]
	var span: float = maxf(box.size[up_axis], 1e-6)
	var out := ArrayMesh.new()
	out.resource_name = am.resource_name
	for s in am.get_surface_count():
		var arrays := am.surface_get_arrays(s)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var nrms: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var n := verts.size()
		var c0 := PackedFloat32Array()
		c0.resize(n * 4)
		var c1 := PackedFloat32Array()
		c1.resize(n * 3)
		for i in n:
			var v: Vector3 = verts[i]
			c0[i * 4] = v.x
			c0[i * 4 + 1] = v.y
			c0[i * 4 + 2] = v.z
			c0[i * 4 + 3] = (v[up_axis] - lo) / span
			var nn: Vector3 = nrms[i] if nrms.size() == n else Vector3.UP
			c1[i * 3] = nn.x
			c1[i * 3 + 1] = nn.y
			c1[i * 3 + 2] = nn.z
		arrays[Mesh.ARRAY_CUSTOM0] = c0
		arrays[Mesh.ARRAY_CUSTOM1] = c1
		var flags: int = (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) | (Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT)
		if am.surface_get_format(s) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS:
			flags |= Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
		out.add_surface_from_arrays(am.surface_get_primitive_type(s), arrays, [], {}, flags)
		out.surface_set_material(s, am.surface_get_material(s))
		out.surface_set_name(s, am.surface_get_name(s))
	_rest_cache[key] = out
	return out


# --- Materials -----------------------------------------------------------------------------------

static var _mats := {}

static func _std(key: String, col: Color, metal: float, rough: float, emis: Color = Color.BLACK, energy: float = 0.0, alpha: float = 1.0) -> StandardMaterial3D:
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(col.r, col.g, col.b, alpha)
	m.metallic = metal
	m.roughness = rough
	if energy > 0.0:
		m.emission_enabled = true
		m.emission = emis
		m.emission_energy_multiplier = energy
	if alpha < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX
	_mats[key] = m
	return m


static func _cloth(col: Color) -> StandardMaterial3D:
	var m := _std("cloth|" + col.to_html(false), col, 0.0, 0.85)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


# --- Geometry helpers ----------------------------------------------------------------------------

static var _rivet_mesh: SphereMesh

static func _rivet(parent: Node3D, pos: Vector3, r: float, mat: Material) -> MeshInstance3D:
	if _rivet_mesh == null:
		_rivet_mesh = SphereMesh.new()
		_rivet_mesh.radius = 0.5
		_rivet_mesh.height = 1.0
		_rivet_mesh.radial_segments = 8
		_rivet_mesh.rings = 4
	var mi := MeshInstance3D.new()
	mi.mesh = _rivet_mesh
	mi.material_override = mat
	mi.position = pos
	mi.scale = Vector3(r, r * 0.7, r) * 2.0
	parent.add_child(mi)
	return mi


## A row of n rivets from a to b.
static func _rivets(parent: Node3D, a: Vector3, b: Vector3, n: int, r: float, mat: Material) -> void:
	for i in n:
		_rivet(parent, a.lerp(b, (float(i) + 0.5) / n), r, mat)


## Armour plate: slab + a slightly inset raised face + rivets round the face.
static func _plate(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, face: Material, rivet: Material, rot: Vector3 = Vector3.ZERO) -> Node3D:
	var n := Node3D.new()
	n.position = pos
	n.rotation = rot
	parent.add_child(n)
	Steam.box(n, size, Vector3.ZERO, mat)
	var f := Vector3(size.x * 0.8, size.y * 0.35, size.z * 0.78)
	Steam.box(n, f, Vector3(0, size.y * 0.5 + f.y * 0.5, 0), face)
	var y := size.y * 0.5 + 0.02
	var ex := size.x * 0.5 - 0.06
	var ez := size.z * 0.5 - 0.06
	var nx := maxi(2, int(size.x / 0.22))
	var nz := maxi(2, int(size.z / 0.22))
	_rivets(n, Vector3(-ex, y, -ez), Vector3(ex, y, -ez), nx, 0.04, rivet)
	_rivets(n, Vector3(-ex, y, ez), Vector3(ex, y, ez), nx, 0.04, rivet)
	_rivets(n, Vector3(-ex, y, -ez), Vector3(-ex, y, ez), nz, 0.04, rivet)
	_rivets(n, Vector3(ex, y, -ez), Vector3(ex, y, ez), nz, 0.04, rivet)
	return n


static func _wedge(parent: Node3D, size: Vector3, pos: Vector3, rot: Vector3, mat: Material, apex: float = 0.5) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var pm := PrismMesh.new()
	pm.size = size
	pm.left_to_right = apex
	mi.mesh = pm
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi


## Cylinder lying along local X (rot "x") or Z (rot "z").
static func _cyl_x(parent: Node3D, r: float, h: float, pos: Vector3, mat: Material, segs: int = 14, r2: float = -1.0) -> MeshInstance3D:
	var c := Steam.cyl(parent, r, h, pos, mat, segs, r2)
	c.rotation.z = PI * 0.5
	return c


static func _cyl_z(parent: Node3D, r: float, h: float, pos: Vector3, mat: Material, segs: int = 14, r2: float = -1.0) -> MeshInstance3D:
	var c := Steam.cyl(parent, r, h, pos, mat, segs, r2)
	c.rotation.x = PI * 0.5
	return c


## Box beam between two points (cross-section w x h).
static func _beam(parent: Node3D, a: Vector3, b: Vector3, w: float, h: float, mat: Material) -> MeshInstance3D:
	var d := b - a
	var mi := Steam.box(parent, Vector3(w, h, d.length()), (a + b) * 0.5, mat)
	var dn := d.normalized()
	mi.basis = Basis.looking_at(dn, Vector3.UP if absf(dn.y) < 0.95 else Vector3.RIGHT)
	return mi


## Round rod between two points.
static func _rod(parent: Node3D, a: Vector3, b: Vector3, r: float, mat: Material, segs: int = 8) -> MeshInstance3D:
	var d := b - a
	var mi := Steam.cyl(parent, r, d.length(), (a + b) * 0.5, mat, segs)
	var dn := d.normalized()
	mi.basis = Basis.looking_at(dn, Vector3.UP if absf(dn.y) < 0.95 else Vector3.RIGHT) * Basis(Vector3.RIGHT, PI * 0.5)
	return mi


## Smooth curved blade lying in the XZ plane around centre c, between angles a0 and a1. It spans
## radii r_in..r_out at the root and narrows to a point along the outer edge at the tip.
static func _crescent(parent: Node3D, c: Vector3, a0: float, a1: float, r_in: float, r_out: float, thick: float, mat: Material, segs: int = 18) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings: Array = []
	for i in segs + 1:
		var f := float(i) / segs
		var t := lerpf(a0, a1, f)
		var d := Vector3(cos(t), 0, sin(t))
		var outer := r_out + 0.04 * sin(f * PI)
		var inner := lerpf(r_in, outer - 0.015, f * f * f)
		var h := Vector3(0, thick * 0.5 * (1.0 - 0.6 * f), 0)
		rings.append([c + d * inner - h, c + d * inner + h, c + d * outer + h, c + d * outer - h])
	var quad := func(p: Vector3, q: Vector3, r: Vector3, s: Vector3):
		var n := (r - p).cross(q - p).normalized()
		for v in [p, q, r, p, r, s]:
			st.set_normal(n)
			st.set_uv(Vector2(v.x, v.z))
			st.add_vertex(v)
	var flip: bool = a1 < a0
	for i in segs:
		for j in 4:
			var p: Vector3 = rings[i][j]
			var q: Vector3 = rings[i][(j + 1) % 4]
			var r: Vector3 = rings[i + 1][(j + 1) % 4]
			var o: Vector3 = rings[i + 1][j]
			if flip:
				quad.call(p, o, r, q)
			else:
				quad.call(p, q, r, o)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	parent.add_child(mi)
	return mi


## Arc of box segments: centre c, radius r, from angle a0 to a1 in the plane spanned by u and v.
static func _arc(parent: Node3D, c: Vector3, r: float, a0: float, a1: float, segs: int, w: float, h: float, mat: Material, u: Vector3 = Vector3.RIGHT, v: Vector3 = Vector3.UP) -> void:
	for i in segs:
		var t0 := lerpf(a0, a1, float(i) / segs)
		var t1 := lerpf(a0, a1, float(i + 1) / segs)
		var p0 := c + (u * cos(t0) + v * sin(t0)) * r
		var p1 := c + (u * cos(t1) + v * sin(t1)) * r
		var dir := (p1 - p0)
		var ext := dir.normalized() * h * 0.2   # overlap so segments don't gap
		var b := _beam(parent, p0 - ext, p1 + ext, w, h, mat)
		# keep the "h" side facing the arc normal
		var nrm := u.cross(v).normalized()
		b.basis = Basis.looking_at(dir.normalized(), nrm)


static func _gauge(parent: Node3D, pos: Vector3, rot: Vector3, r: float, brass: Material, face_col: Color) -> void:
	var g := Node3D.new()
	g.position = pos
	g.rotation = rot
	parent.add_child(g)
	_cyl_z(g, r, 0.08, Vector3.ZERO, brass, 14)
	_cyl_z(g, r * 0.8, 0.02, Vector3(0, 0, 0.045), Steam.glow(face_col, 1.4), 14)
	Steam.box(g, Vector3(0.025, r * 0.7, 0.02), Vector3(r * 0.15, r * 0.2, 0.06), _std("needle", Color(0.05, 0.04, 0.03), 0.3, 0.5)).rotation.z = -0.6


## Merge every static mesh under `root` into one MeshInstance (one surface per material).
## Nodes in `keep` (and their subtrees) are left alone so they can animate.
static func _merge(root: Node3D, keep: Array) -> void:
	var groups := {}   # material -> SurfaceTool
	var order: Array = []
	var done: Array = []
	_collect(root, root, Transform3D(), keep, groups, order, done)
	if done.size() < 2:
		return
	var mesh := ArrayMesh.new()
	for m in order:
		var st: SurfaceTool = groups[m]
		st.commit(mesh)
		mesh.surface_set_material(mesh.get_surface_count() - 1, m)
	var mi := MeshInstance3D.new()
	mi.name = "Merged"
	mi.mesh = mesh
	root.add_child(mi)
	for n in done:
		var node := n as MeshInstance3D
		if node.get_child_count() == 0:
			node.get_parent().remove_child(node)
			node.free()
		else:
			node.mesh = null


static func _collect(root: Node3D, n: Node, xf: Transform3D, keep: Array, groups: Dictionary, order: Array, done: Array) -> void:
	for c in n.get_children():
		if c in keep or not (c is Node3D):
			continue
		var t: Transform3D = xf * (c as Node3D).transform
		if c is MeshInstance3D and (c as MeshInstance3D).mesh != null and (c as MeshInstance3D).material_override != null and (c as MeshInstance3D).visible:
			var mi := c as MeshInstance3D
			var m: Material = mi.material_override
			if not groups.has(m):
				var st := SurfaceTool.new()
				st.begin(Mesh.PRIMITIVE_TRIANGLES)
				groups[m] = st
				order.append(m)
			for s in mi.mesh.get_surface_count():
				(groups[m] as SurfaceTool).append_from(mi.mesh, s, t)
			done.append(mi)
		_collect(root, c, t, keep, groups, order, done)


static func _part(hero) -> Node3D:
	var n := Node3D.new()
	n.top_level = true
	hero.add_child(n)
	return n


static func _add(parts: Array, node: Node3D, bone: String, offset: Vector3, basis: Basis = Basis(), extra: Dictionary = {}) -> Dictionary:
	var e := {"node": node, "bone": bone, "offset": offset, "basis": basis}
	e.merge(extra)
	parts.append(e)
	return e


# --- Build ---------------------------------------------------------------------------------------

## Returns an Array of {node, bone, offset, basis, ...} for hero.update_parts().
static func build(hero) -> Array:
	var parts: Array = []
	var col: Color = D.TEAM_COLORS[hero.team]
	var blue: bool = hero.team == D.TEAM_BLUE
	var k := {
		"col": col,
		"enamel": Steam.metal(D.TEAM_ENAMEL[0 if blue else 1], 0.0, 0.35, 1.0, 0.45),
		"brass": Steam.brass(1.0),
		"copper": Steam.copper(),
		"iron": Steam.iron(1.0),
		"dark": Steam.metal(Color(0.07, 0.065, 0.06), 0.0, 0.8, 0.6, 0.5),
		"steel": Steam.metal(Steam.STEEL, 0.0, 0.3, 0.0, 0.3),
		"blade": Steam.metal(Color(0.62, 0.63, 0.66), 0.0, 0.15, 0.0, 0.18),
		"glow": Steam.glow(col, 3.0),
		"hot": Steam.glow(Color(1.0, 0.5, 0.15), 3.5),
		"cloth": _cloth(Color(0.12, 0.26, 0.62) if blue else Color(0.62, 0.12, 0.1)),
		"ivory": _std("ivory", Color(0.86, 0.82, 0.72), 0.05, 0.42),
		"ceramic": _std("ceramic", Color(0.92, 0.9, 0.86), 0.0, 0.12),
		"rubber": _std("rubber", Color(0.05, 0.045, 0.04), 0.0, 0.8),
	}
	match hero.spec.frame:
		"assault":
			_assault(hero, parts, k)
		"skirmish":
			if int(hero.spec.get("dual_level", 0)) > 0:
				_ronin(hero, parts, k)
			else:
				_razor(hero, parts, k)
		"artillery":
			_artillery(hero, parts, k)
		"reactor":
			_reactor(hero, parts, k)
		"crawler":
			_crawler(hero, parts, k)
		"dozer":
			_dozer(hero, parts, k)
		"aero":
			_aero(hero, parts, k)
		"clinic":
			_clinic(hero, parts, k)
		"sentinel":
			_sentinel(hero, parts, k)
		"bulwark":
			_bulwark(hero, parts, k)
		"foundry":
			_foundry(hero, parts, k)
		"cryo":
			_cryo(hero, parts, k)
		"gunner":
			_gunner(hero, parts, k)
		"engineer":
			_engineer(hero, parts, k)
		"clockwork":
			_clockwork(hero, parts, k)
		"forge":
			_forge(hero, parts, k)
		"coil":
			_coil(hero, parts, k)
		"mantlet":
			_mantlet(hero, parts, k)
		"hex":
			_hex(hero, parts, k)
		"lark":
			_lark(hero, parts, k)
		"tracker":
			_tracker(hero, parts, k)
	for p in parts:
		var keep: Array = []
		for a in p.get("anim", []):
			keep.append(a.node)
		if p.has("spin"):
			keep.append(p.spin)
		for a in p.get("arcs", []):
			keep.append(a)
		if p.has("orb"):
			keep.append(p.orb)
		if not p.get("no_merge", false):
			_merge(p.node, keep)
		for mi in (p.node as Node3D).find_children("*", "MeshInstance3D", true, false):
			(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	return parts


static func _anim(node: Node3D, t: String, extra: Dictionary) -> Dictionary:
	var a := {"node": node, "t": t, "base_pos": node.position, "base_rot": node.rotation, "base_scale": node.scale}
	a.merge(extra)
	return a


# VANGUARD — siege frame: layered riveted pauldrons, a boiler backpack with twin smokestacks and
# pumping pistons, a glowing furnace grille on the chest.
static func _assault(hero, parts: Array, k: Dictionary) -> void:
	for side in [-1.0, 1.0]:
		var arm := "UpperArm.L" if side > 0 else "UpperArm.R"
		var pd := _part(hero)
		# Three overlapping lames stepping down the arm, the top one enamelled with a brass rim.
		_plate(pd, Vector3(1.2, 0.26, 1.2), Vector3(0, 0.12, 0), k.iron, k.enamel, k.brass)
		Steam.box(pd, Vector3(1.26, 0.07, 1.26), Vector3(0, 0.0, 0), k.brass)
		for j in 2:
			var lame := Steam.box(pd, Vector3(0.3, 0.2, 1.1 - j * 0.12), Vector3(side * (0.62 + j * 0.2), -0.12 - j * 0.16, 0), k.iron)
			lame.rotation.z = -0.5 * side
			_rivets(pd, Vector3(side * (0.66 + j * 0.2), -0.04 - j * 0.16, -0.4), Vector3(side * (0.66 + j * 0.2), -0.04 - j * 0.16, 0.4), 3, 0.035, k.brass)
		# Raised ridge + a stubby exhaust on each shoulder.
		Steam.box(pd, Vector3(0.16, 0.16, 1.0), Vector3(side * 0.1, 0.36, 0), k.dark)
		_cyl_z(pd, 0.09, 0.3, Vector3(side * 0.35, 0.33, -0.55), k.copper, 8)
		_add(parts, pd, arm, Vector3(0.18 * side, 0.55, -0.05), Basis(Vector3(0, 0, 1), -0.28 * side))
	# Boiler backpack: horizontal copper drum, iron saddle, twin stacks, gauges, pumping pistons.
	var bp := _part(hero)
	_plate(bp, Vector3(1.5, 0.9, 0.5), Vector3(0, -0.05, 0.2), k.iron, k.enamel, k.brass, Vector3(-PI * 0.5, 0, 0))
	_cyl_x(bp, 0.42, 1.5, Vector3(0, 0.15, -0.25), k.copper, 18)
	for x in [-0.6, 0.0, 0.6]:
		_cyl_x(bp, 0.45, 0.08, Vector3(x, 0.15, -0.25), k.brass, 18)
	_cyl_x(bp, 0.46, 0.05, Vector3(-0.77, 0.15, -0.25), k.iron, 18)
	_cyl_x(bp, 0.46, 0.05, Vector3(0.77, 0.15, -0.25), k.iron, 18)
	for side in [-1.0, 1.0]:
		var st := Steam.chimney(bp, Vector3(0.5 * side, 0.3, -0.35), 1.85, 0.2, 0.7)
		Steam.band(st, 0.23, Vector3(0, 1.2, 0), k.brass, 0.06)
		Steam.cyl(st, 0.3, 0.1, Vector3(0, 1.95, 0), k.dark, 12, 0.34)   # spark-arrester crown
	_gauge(bp, Vector3(0, 0.15, -0.69), Vector3(0, PI, 0), 0.17, k.brass, Color(1.0, 0.85, 0.55))
	var anims: Array = []
	for side in [-1.0, 1.0]:
		_cyl_x(bp, 0.1, 0.3, Vector3(0.95 * side, 0.55, -0.05), k.dark, 10)   # cylinder housing (lying)
		var rod := Steam.cyl(bp, 0.045, 0.6, Vector3(0.95 * side, 0.85, -0.05), k.steel, 8)
		var head := Steam.cyl(rod, 0.08, 0.12, Vector3(0, 0.3, 0), k.brass, 8)
		head.name = "PistonHead"
		Steam.cyl(bp, 0.11, 0.55, Vector3(0.95 * side, 0.45, -0.05), k.iron, 10)
		anims.append(_anim(rod, "piston", {"axis": Vector3.UP, "amp": 0.12, "speed": 7.0, "ph": 0.0 if side > 0 else PI}))
	_add(parts, bp, "Chest", Vector3(0, 0.3, -0.85), Basis(Vector3.RIGHT, -0.12), {"anim": anims})
	# Furnace grille on the chest.
	var grille := _part(hero)
	Steam.box(grille, Vector3(1.05, 0.62, 0.16), Vector3.ZERO, k.brass)
	Steam.box(grille, Vector3(0.9, 0.48, 0.1), Vector3(0, 0, 0.05), k.dark)
	var bars := Node3D.new()
	grille.add_child(bars)
	for j in 4:
		Steam.box(bars, Vector3(0.8, 0.045, 0.06), Vector3(0, -0.18 + j * 0.12, 0.1), Steam.glow(Color(1.0, 0.42, 0.08), 1.2))
	_rivets(grille, Vector3(-0.47, 0.27, 0.09), Vector3(0.47, 0.27, 0.09), 5, 0.035, k.iron)
	_rivets(grille, Vector3(-0.47, -0.27, 0.09), Vector3(0.47, -0.27, 0.09), 5, 0.035, k.iron)
	_add(parts, grille, "Torso", Vector3(0, -0.1, 0.75), Basis(), {"anim": [_anim(bars, "throb", {"amp": 0.05, "speed": 9.0, "ph": 0.0})]})


# RAZOR — hunter frame: two scything mantis blades sweeping forward, a dorsal spine of fins and a
# spinning cog, glowing team edges.
static func _razor(hero, parts: Array, k: Dictionary) -> void:
	for side in [-1.0, 1.0]:
		var bl := _part(hero)
		# Shoulder hub: copper drum with brass end caps.
		_cyl_x(bl, 0.3, 0.42, Vector3.ZERO, k.copper, 14)
		_cyl_x(bl, 0.33, 0.07, Vector3(0.22 * side, 0, 0), k.brass, 14)
		_rivets(bl, Vector3(0.26 * side, 0.22, -0.1), Vector3(0.26 * side, -0.22, 0.1), 3, 0.04, k.iron)
		# Arm strut then a curved scythe blade arcing forward and inward.
		_beam(bl, Vector3(0, 0, 0), Vector3(0.15 * side, -0.1, 0.9), 0.16, 0.22, k.iron)
		# A forged crescent: flat to the camera, broad at the root and drawn out to a point.
		var c := Vector3(-0.9 * side, -0.15, 0.9)
		var a0 := 0.0 if side > 0 else PI
		var a1: float = a0 + 1.45 * side
		_crescent(bl, c, a0, a1, 0.76, 1.08, 0.075, k.blade)
		_crescent(bl, c, a0, a1, 1.06, 1.14, 0.035, k.glow)          # cutting edge
		_crescent(bl, c + Vector3(0, 0.045, 0), a0, a1 - 0.45 * side, 0.74, 0.84, 0.06, k.brass)   # spine
		_add(parts, bl, "Chest", Vector3(0.95 * side, 0.2, 0.15), Basis(Vector3.RIGHT, -0.12))
	var fins := _part(hero)
	for j in 4:
		_wedge(fins, Vector3(0.95 - j * 0.16, 1.0 - j * 0.16, 0.07), Vector3(0, 0.45, -j * 0.42), Vector3(0, PI * 0.5, 0), k.copper, 0.2)
		_wedge(fins, Vector3(0.75 - j * 0.14, 0.12, 0.09), Vector3(0, 0.02, -j * 0.42), Vector3(0, PI * 0.5, 0), k.glow, 0.2)
	Steam.box(fins, Vector3(0.24, 0.16, 1.55), Vector3(0, 0, -0.62), k.iron)
	var g := Steam.gear(fins, Vector3(0, 0.05, -0.45), Vector3(PI * 0.5, 0, 0), 0.42, k.brass, 10)
	g.name = "PartSpin"
	_add(parts, fins, "Chest", Vector3(0, 0.5, -0.55), Basis(), {"spin": g})


# RONIN — blade frame: a long katana on each side (the off-hand one is hidden until dual_level),
# a crescent maedate crest on the head and a team sashimono banner on the back.
static func _ronin(hero, parts: Array, k: Dictionary) -> void:
	for side in [1.0, -1.0]:
		var sw := _part(hero)
		var blade := Node3D.new()   # +Z = point
		sw.add_child(blade)
		_cyl_z(blade, 0.07, 0.5, Vector3(0, 0, -0.35), k.cloth, 8)                 # wrapped grip
		for j in 4:
			Steam.band(blade, 0.075, Vector3(0, 0, -0.52 + j * 0.12), k.brass, 0.03).rotation.x = PI * 0.5
		_cyl_z(blade, 0.22, 0.06, Vector3(0, 0, -0.07), k.brass, 10)               # tsuba
		var b1 := Steam.box(blade, Vector3(0.06, 0.2, 2.2), Vector3(0, 0.02, 1.05), k.blade)
		b1.rotation.x = -0.04                                                           # slight curve
		Steam.box(blade, Vector3(0.07, 0.05, 2.15), Vector3(0, -0.09, 1.08), k.glow).rotation.x = -0.04
		_wedge(blade, Vector3(0.06, 0.24, 0.3), Vector3(0, 0.0, 2.25), Vector3(PI * 0.5, 0, PI * 0.5), k.blade)
		# Scabbard mount on the hip.
		Steam.box(sw, Vector3(0.22, 0.34, 0.5), Vector3(0, -0.12, -0.55), k.iron)
		_rivets(sw, Vector3(0.12 * side, 0.0, -0.75), Vector3(0.12 * side, 0.0, -0.35), 3, 0.035, k.brass)
		_add(parts, sw, "Chest", Vector3(0.9 * side, 0.0, 0.25), Basis(Vector3.RIGHT, 0.12) * Basis(Vector3.UP, 0.1 * side), {"no_merge": side < 0})
	# Sashimono banner: pole, crossbar, team cloth with a brass mon.
	var bn := _part(hero)
	Steam.cyl(bn, 0.05, 3.0, Vector3(0, 1.5, 0), k.dark, 8)
	Steam.box(bn, Vector3(0.06, 0.06, 0.9), Vector3(0, 2.95, 0.4), k.dark)
	var flag := Node3D.new()
	flag.position = Vector3(0, 2.95, 0.0)
	bn.add_child(flag)
	Steam.box(flag, Vector3(0.03, 1.5, 0.85), Vector3(0, -0.78, 0.45), k.cloth)
	_cyl_x(flag, 0.2, 0.05, Vector3(0, -0.6, 0.45), k.brass, 14)
	_cyl_x(flag, 0.12, 0.06, Vector3(0, -0.6, 0.45), k.glow, 10)
	Steam.sphere(bn, 0.08, Vector3(0, 3.05, 0), k.brass)
	Steam.box(bn, Vector3(0.4, 0.3, 0.3), Vector3(0, 0.1, 0), k.iron)
	_add(parts, bn, "Chest", Vector3(0.25, 0.15, -0.75), Basis(Vector3.RIGHT, -0.12), {"anim": [_anim(flag, "flap", {"axis": Vector3(0, 1, 0), "amp": 0.12, "speed": 2.6, "ph": 0.0})]})
	# Kabuto crest: a brass crescent rising from the head.
	var crest := _part(hero)
	_arc(crest, Vector3(0, 0.75, 0), 0.75, PI * 1.15, PI * 1.85, 7, 0.06, 0.16, k.brass)
	Steam.box(crest, Vector3(0.1, 0.32, 0.12), Vector3(0, 0.12, 0), k.brass)
	Steam.sphere(crest, 0.09, Vector3(0, 0.05, 0.06), k.glow)
	_add(parts, crest, "Head", Vector3(0, 0.55, 0.45), Basis(Vector3.RIGHT, -0.25))


# LONGBOW — artillery frame: six-tube rocket pod on one shoulder, a long mortar on the other, an
# ammo drum and a stereo rangefinder.
static func _artillery(hero, parts: Array, k: Dictionary) -> void:
	var pod := _part(hero)
	_plate(pod, Vector3(1.1, 0.75, 1.2), Vector3(0, 0, 0), k.iron, k.enamel, k.brass, Vector3(-PI * 0.5, 0, 0))
	for ix in 3:
		for iy in 2:
			var p := Vector3(-0.32 + ix * 0.32, -0.15 + iy * 0.32, 0.62)
			_cyl_z(pod, 0.14, 0.1, p, k.brass, 12)
			_cyl_z(pod, 0.1, 0.08, p + Vector3(0, 0, 0.03), k.dark, 10)
			Steam.sphere(pod, 0.085, p + Vector3(0, 0, 0.02), k.copper, 1.0).scale = Vector3(1, 1, 1.6)
	Steam.box(pod, Vector3(0.16, 0.3, 0.9), Vector3(-0.62, 0, -0.1), k.dark)
	_add(parts, pod, "Chest", Vector3(0.9, 0.75, -0.25), Basis(Vector3.RIGHT, -0.35) * Basis(Vector3.UP, 0.08))
	var mortar := _part(hero)
	Steam.cyl(mortar, 0.27, 2.3, Vector3(0, 1.15, 0), k.brass, 16)
	for y in [0.5, 1.15, 1.8]:
		Steam.band(mortar, 0.29, Vector3(0, y, 0), k.iron, 0.12)
	Steam.cyl(mortar, 0.36, 0.42, Vector3(0, 2.4, 0), k.iron, 16, 0.32)    # muzzle brake
	Steam.cyl(mortar, 0.22, 0.1, Vector3(0, 2.62, 0), k.dark, 14)
	for j in 4:
		var a := TAU * j / 4.0
		Steam.box(mortar, Vector3(0.12, 0.3, 0.05), Vector3(cos(a) * 0.36, 2.4, sin(a) * 0.36), k.dark).rotation.y = -a
	_rod(mortar, Vector3(0.3, 0.1, 0), Vector3(0.3, 1.4, 0), 0.06, k.steel)    # recoil springs
	_rod(mortar, Vector3(-0.3, 0.1, 0), Vector3(-0.3, 1.4, 0), 0.06, k.steel)
	Steam.box(mortar, Vector3(0.85, 0.45, 0.8), Vector3(0, 0, 0), k.iron)
	_rivets(mortar, Vector3(-0.38, 0.24, -0.35), Vector3(0.38, 0.24, -0.35), 4, 0.04, k.brass)
	_rivets(mortar, Vector3(-0.38, 0.24, 0.35), Vector3(0.38, 0.24, 0.35), 4, 0.04, k.brass)
	Steam.steam(mortar, Vector3(0, 2.8, 0), 0.35, 0.18)
	_add(parts, mortar, "Chest", Vector3(-0.8, 0.55, -0.75), Basis(Vector3.RIGHT, -0.75) * Basis(Vector3.FORWARD, 0.15))
	var drum := _part(hero)
	_cyl_x(drum, 0.55, 0.9, Vector3.ZERO, k.copper, 18)
	for x in [-0.32, 0.0, 0.32]:
		_cyl_x(drum, 0.58, 0.06, Vector3(x, 0, 0), k.brass, 18)
	_cyl_x(drum, 0.2, 1.0, Vector3.ZERO, k.iron, 10)
	for j in 5:   # ammo belt feeding the pod
		var shell := Steam.cyl(drum, 0.07, 0.3, Vector3(0.3, 0.45 + j * 0.05, 0.25 + j * 0.15), k.brass, 8)
		shell.rotation.z = PI * 0.5
	_add(parts, drum, "Chest", Vector3(0.1, 0.1, -0.95))
	var scope := _part(hero)
	for side in [-1.0, 1.0]:
		_cyl_z(scope, 0.11, 0.7, Vector3(0.17 * side, 0, 0), k.brass, 10)
		_cyl_z(scope, 0.13, 0.1, Vector3(0.17 * side, 0, 0.35), k.dark, 10)
		Steam.sphere(scope, 0.09, Vector3(0.17 * side, 0, 0.38), k.glow)
	Steam.box(scope, Vector3(0.3, 0.12, 0.25), Vector3(0, 0, -0.1), k.iron)
	_add(parts, scope, "Head", Vector3(0.5, 0.25, 0.2))


# TESLA — reactor frame: a stepped tesla coil with ceramic insulators, a brass toroid and an arcing
# orb, glass capacitor columns on the shoulders and a reactor ring on the chest.
static func _reactor(hero, parts: Array, k: Dictionary) -> void:
	var col: Color = k.col
	var coil := _part(hero)
	_cyl_z(coil, 0.55, 0.45, Vector3(0, 0.05, 0.1), k.iron, 16)            # backpack drum (faces back)
	Steam.cyl(coil, 0.55, 0.45, Vector3(0, 0, 0), k.iron, 16)
	Steam.band(coil, 0.56, Vector3(0, 0.2, 0), k.brass, 0.08)
	_rivets(coil, Vector3(-0.45, 0.24, -0.3), Vector3(0.45, 0.24, -0.3), 4, 0.04, k.brass)
	for j in 3:
		Steam.cyl(coil, 0.32 - j * 0.04, 0.08, Vector3(0, 0.32 + j * 0.16, 0), k.ceramic, 14, 0.36 - j * 0.04)
	Steam.cyl(coil, 0.17, 1.6, Vector3(0, 1.3, 0), k.copper, 12)
	for j in 9:
		Steam.band(coil, 0.2, Vector3(0, 0.62 + j * 0.15, 0), k.copper if j % 2 == 0 else k.brass, 0.07)
	Steam.cyl(coil, 0.06, 0.4, Vector3(0, 2.25, 0), k.steel, 8)
	var tor := Steam.band(coil, 0.42, Vector3(0, 2.2, 0), k.brass, 0.2)
	tor.name = "Toroid"
	var orb := Steam.sphere(coil, 0.34, Vector3(0, 2.62, 0), Steam.glow(col, 5.0))
	Steam.sphere(coil, 0.44, Vector3(0, 2.62, 0), _std("orbglass|" + col.to_html(false), col.lightened(0.4), 0.0, 0.05, col, 1.2, 0.22))
	var l := OmniLight3D.new()
	l.light_color = col
	l.light_energy = 2.0
	l.omni_range = 6.0
	l.position = Vector3(0, 2.62, 0)
	coil.add_child(l)
	var arcs: Array = []
	for j in 4:
		var arc := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.05, 0.05, 1.0)
		arc.mesh = bm
		arc.material_override = Steam.glow(col.lightened(0.5), 8.0)
		arc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		coil.add_child(arc)
		arcs.append(arc)
	_add(parts, coil, "Chest", Vector3(0, 0.35, -0.95), Basis(), {"arcs": arcs, "orb": orb, "arc_tip": Vector3(0, 2.62, 0),
		"anim": [_anim(orb, "throb", {"amp": 0.12, "speed": 11.0, "ph": 0.0})]})
	for side in [-1.0, 1.0]:
		var cap := _part(hero)
		var core := Steam.cyl(cap, 0.13, 1.1, Vector3.ZERO, Steam.glow(col, 2.6), 10)
		Steam.cyl(cap, 0.22, 1.1, Vector3.ZERO, _std("glass", Color(0.75, 0.85, 0.9), 0.0, 0.05, Color.BLACK, 0.0, 0.2), 12)
		for y in [-0.6, 0.6]:
			Steam.cyl(cap, 0.27, 0.16, Vector3(0, y, 0), k.brass, 12)
			_rivets(cap, Vector3(-0.2, y, 0.17), Vector3(0.2, y, 0.17), 3, 0.03, k.iron)
		for j in 3:
			var a := TAU * j / 3.0
			Steam.cyl(cap, 0.03, 1.2, Vector3(cos(a) * 0.24, 0, sin(a) * 0.24), k.brass, 6)
		Steam.cyl(cap, 0.05, 0.35, Vector3(0, 0.85, 0), k.steel, 6)
		Steam.sphere(cap, 0.07, Vector3(0, 1.05, 0), Steam.glow(col.lightened(0.4), 4.0))
		_add(parts, cap, "Chest", Vector3(0.85 * side, 0.1, -0.5), Basis(Vector3.FORWARD, 0.22 * side),
			{"anim": [_anim(core, "throb", {"amp": 0.08, "speed": 6.0, "ph": side})]})
	var ring := _part(hero)
	_cyl_z(ring, 0.36, 0.1, Vector3.ZERO, k.iron, 18)
	Steam.band(ring, 0.3, Vector3(0, 0, 0.05), Steam.glow(col, 3.5), 0.09).rotation.x = PI * 0.5
	_cyl_z(ring, 0.14, 0.14, Vector3(0, 0, 0.04), k.brass, 10)
	var spokes := Node3D.new()
	spokes.position = Vector3(0, 0, 0.1)
	ring.add_child(spokes)
	for j in 3:
		Steam.box(spokes, Vector3(0.06, 0.5, 0.03), Vector3.ZERO, k.brass).rotation.z = TAU * j / 6.0
	_add(parts, ring, "Chest", Vector3(0, 0.15, 0.62), Basis(), {"anim": [_anim(spokes, "spin", {"axis": Vector3.BACK, "speed": 4.0})]})


# IRONCLAD — crawler frame (tracks come from chassis.gd): a heavy shoulder cannon with recoil
# cylinders and muzzle brake, a commander's cupola and a riveted mantlet.
static func _crawler(hero, parts: Array, k: Dictionary) -> void:
	var gun := _part(hero)
	Steam.box(gun, Vector3(0.75, 0.6, 0.95), Vector3(0, 0, -0.1), k.iron)
	_plate(gun, Vector3(0.8, 0.12, 1.0), Vector3(0, 0.34, -0.1), k.iron, k.enamel, k.brass)
	_cyl_z(gun, 0.2, 2.6, Vector3(0, 0.02, 1.55), k.dark, 14)
	_cyl_z(gun, 0.26, 0.5, Vector3(0, 0.02, 0.5), k.iron, 14)
	for z in [1.1, 2.0]:
		_cyl_z(gun, 0.23, 0.08, Vector3(0, 0.02, z), k.brass, 14)
	_cyl_z(gun, 0.3, 0.45, Vector3(0, 0.02, 2.95), k.iron, 14)     # muzzle brake
	Steam.box(gun, Vector3(0.75, 0.12, 0.25), Vector3(0, 0.02, 2.95), k.dark)
	for side in [-1.0, 1.0]:
		_cyl_z(gun, 0.09, 0.9, Vector3(0.28 * side, -0.18, 0.75), k.steel, 8)
	_rivets(gun, Vector3(0.39, 0.15, -0.5), Vector3(0.39, 0.15, 0.3), 4, 0.04, k.brass)
	_rivets(gun, Vector3(-0.39, 0.15, -0.5), Vector3(-0.39, 0.15, 0.3), 4, 0.04, k.brass)
	_add(parts, gun, "Chest", Vector3(-0.95, 0.45, 0.1), Basis(Vector3.RIGHT, -0.06))
	var cup := _part(hero)
	Steam.cyl(cup, 0.36, 0.3, Vector3.ZERO, k.iron, 16)
	Steam.cyl(cup, 0.38, 0.08, Vector3(0, 0.15, 0), k.brass, 16)
	Steam.sphere(cup, 0.34, Vector3(0, 0.18, 0), k.enamel, 0.45)
	for j in 6:
		var a := TAU * j / 6.0
		Steam.box(cup, Vector3(0.12, 0.06, 0.04), Vector3(cos(a) * 0.36, 0.05, sin(a) * 0.36), k.glow).rotation.y = -a + PI * 0.5
	Steam.cyl(cup, 0.05, 0.55, Vector3(0.15, 0.45, 0.05), k.brass, 6)       # periscope
	Steam.box(cup, Vector3(0.1, 0.1, 0.14), Vector3(0.15, 0.72, 0.1), k.brass)
	_add(parts, cup, "Head", Vector3(0, 0.5, -0.1))
	var mant := _part(hero)
	_plate(mant, Vector3(1.25, 0.18, 0.8), Vector3.ZERO, k.iron, k.enamel, k.brass, Vector3(PI * 0.5, 0, 0))
	for side in [-1.0, 1.0]:
		Steam.sphere(mant, 0.1, Vector3(0.45 * side, 0.15, 0.15), Steam.glow(Color(1.0, 0.82, 0.5), 4.0))
	_add(parts, mant, "Chest", Vector3(0.15, -0.05, 0.55), Basis(Vector3.RIGHT, 0.15))


# DOZER — melee hybrid on the crawler chassis. A wide plough blade with a spinning saw, hazard
# stripes and side rippers. The treads themselves come from chassis.gd and roll as it drives.
static func _dozer(hero, parts: Array, k: Dictionary) -> void:
	var blade := _part(hero)
	# Angled plough: a broad iron slab, an enamelled face and an amber cutting edge.
	var slab := Steam.box(blade, Vector3(2.6, 0.9, 0.16), Vector3(0, 0.15, 0.55), k.iron)
	slab.rotation.x = -0.55
	_plate(blade, Vector3(2.35, 0.55, 0.08), Vector3(0, 0.28, 0.72), k.iron, k.enamel, k.brass, Vector3(-0.55, 0, 0))
	var edge := Steam.box(blade, Vector3(2.5, 0.08, 0.1), Vector3(0, -0.22, 0.95), k.hot)
	edge.rotation.x = -0.55
	for side in [-1.0, 1.0]:
		var cheek := Steam.box(blade, Vector3(0.12, 0.7, 0.7), Vector3(1.22 * side, 0.05, 0.35), k.dark)
		cheek.rotation.x = -0.4
		cheek.rotation.z = -0.25 * side
		_rivets(blade, Vector3(0.95 * side, 0.35, 0.35), Vector3(0.95 * side, -0.05, 0.7), 3, 0.035, k.brass)
	# Saw axle points forward; update_parts spins this node around its local up, which is that axle.
	var saw := Node3D.new()
	saw.position = Vector3(0, 0.05, 0.85)
	saw.rotation.x = PI * 0.5
	blade.add_child(saw)
	Steam.gear(saw, Vector3.ZERO, Vector3.ZERO, 0.42, k.brass, 12)
	Steam.cyl(saw, 0.08, 0.1, Vector3.ZERO, k.iron, 8)
	_add(parts, blade, "Chest", Vector3(0, -0.15, 1.15), Basis(), {"spin": saw})
	# Side rippers, one on each arm, so the silhouette reads wider than Ironclad's gun.
	for side in [-1.0, 1.0]:
		var rip := _part(hero)
		Steam.box(rip, Vector3(0.7, 0.16, 0.22), Vector3(0.15 * side, 0, 0.4), k.iron)
		for j in 3:
			var tooth := Steam.box(rip, Vector3(0.16, 0.22, 0.1), Vector3(0.15 * side, -0.16, 0.15 + j * 0.22), k.steel)
			tooth.rotation.x = 0.4
		Steam.box(rip, Vector3(0.55, 0.08, 0.16), Vector3(0.15 * side, 0.12, 0.4), k.enamel)
		var arm := "UpperArm.L" if side > 0 else "UpperArm.R"
		_add(parts, rip, arm, Vector3(0.35 * side, -0.15, 0.35))


# ZEPHYR — gyro frame (gondola + rotors from chassis.gd): flapping ornithopter wings, a wind-vane
# mast with spinning anemometer cups and aviator goggles.
static func _aero(hero, parts: Array, k: Dictionary) -> void:
	var anims: Array = []
	var w := _part(hero)
	Steam.box(w, Vector3(0.7, 0.55, 0.35), Vector3(0, 0, 0), k.iron)
	_cyl_x(w, 0.15, 0.95, Vector3(0, 0.1, -0.05), k.brass, 10)
	for side in [-1.0, 1.0]:
		var wing := Node3D.new()
		wing.position = Vector3(0.45 * side, 0.12, -0.05)
		w.add_child(wing)
		# Brass spars fanning out, ivory canvas stretched between, team-painted tips.
		for j in 4:
			var tip := Vector3(side * (2.1 - j * 0.32), 0.55 - j * 0.32, -0.25 - j * 0.28)
			_rod(wing, Vector3.ZERO, tip, 0.035, k.brass, 6)
		var canvas := _wedge(wing, Vector3(2.1, 1.0, 0.03), Vector3(side * 1.0, 0.18, -0.35), Vector3(0, 0, 0), k.ivory, 0.0 if side > 0 else 1.0)
		canvas.rotation = Vector3(-0.35, 0, 0)
		canvas.scale = Vector3(1, 1, 1)
		var tipm := _wedge(wing, Vector3(0.6, 0.35, 0.04), Vector3(side * 1.85, 0.46, -0.27), Vector3(-0.35, 0, 0), k.enamel, 0.0 if side > 0 else 1.0)
		tipm.name = "Tip"
		anims.append(_anim(wing, "flap", {"axis": Vector3(0, 0, 1.0 * side), "amp": 0.18, "speed": 3.2, "ph": 0.0}))
	_add(parts, w, "Chest", Vector3(0, 0.45, -0.6), Basis(Vector3.RIGHT, -0.1), {"anim": anims})
	var mast := _part(hero)
	Steam.cyl(mast, 0.05, 1.2, Vector3(0, 0.6, 0), k.brass, 8)
	Steam.cyl(mast, 0.12, 0.15, Vector3(0, 0.05, 0), k.iron, 10)
	var cups := Node3D.new()
	cups.position = Vector3(0, 1.25, 0)
	mast.add_child(cups)
	for j in 3:
		var a := TAU * j / 3.0
		_rod(cups, Vector3.ZERO, Vector3(cos(a), 0, sin(a)) * 0.42, 0.025, k.brass, 6)
		Steam.sphere(cups, 0.1, Vector3(cos(a), 0, sin(a)) * 0.45, k.copper, 0.8)
	Steam.sphere(cups, 0.07, Vector3.ZERO, k.glow)
	var vane := Node3D.new()
	vane.position = Vector3(0, 1.0, 0)
	mast.add_child(vane)
	Steam.box(vane, Vector3(0.03, 0.03, 0.8), Vector3(0, 0, -0.1), k.brass)
	_wedge(vane, Vector3(0.35, 0.35, 0.03), Vector3(0, 0, -0.55), Vector3(0, PI * 0.5, 0), k.enamel)
	_add(parts, mast, "Chest", Vector3(0.35, 0.65, -0.35), Basis(), {"anim": [_anim(cups, "spin", {"axis": Vector3.UP, "speed": 9.0}), _anim(vane, "flap", {"axis": Vector3.UP, "amp": 0.3, "speed": 0.7, "ph": 0.0})]})
	var gog := _part(hero)
	Steam.box(gog, Vector3(0.75, 0.08, 0.1), Vector3(0, 0, -0.05), k.rubber)
	for side in [-1.0, 1.0]:
		_cyl_z(gog, 0.15, 0.16, Vector3(0.18 * side, 0, 0.05), k.brass, 12)
		_cyl_z(gog, 0.11, 0.03, Vector3(0.18 * side, 0, 0.14), Steam.glow(Color(1.0, 0.75, 0.4), 2.0), 12)
	_add(parts, gog, "Head", Vector3(0, 0.05, 0.42))


# SALVE — clinic frame: ivory medical cabinet with red-cross enamel (on top, readable from the
# camera), glass reservoirs of glowing tonic, a spinning ambulance beacon and an injector boom.
static func _clinic(hero, parts: Array, k: Dictionary) -> void:
	var red := _std("redcross", Color(0.75, 0.06, 0.05), 0.1, 0.35, Color(0.9, 0.1, 0.06), 0.35)
	var tonic := Steam.glow(Color(0.4, 0.95, 0.55), 2.4)
	var glass := _std("glass", Color(0.75, 0.85, 0.9), 0.0, 0.05, Color.BLACK, 0.0, 0.2)
	var rack := _part(hero)
	Steam.box(rack, Vector3(1.25, 0.95, 0.55), Vector3(0, 0, 0), k.ivory)
	Steam.box(rack, Vector3(1.32, 0.08, 0.62), Vector3(0, 0.5, 0), k.brass)
	Steam.box(rack, Vector3(1.32, 0.08, 0.62), Vector3(0, -0.5, 0), k.brass)
	# Red cross on the back face and on the lid.
	Steam.box(rack, Vector3(0.18, 0.6, 0.03), Vector3(0, 0, -0.29), red)
	Steam.box(rack, Vector3(0.6, 0.18, 0.03), Vector3(0, 0, -0.29), red)
	Steam.box(rack, Vector3(0.2, 0.03, 0.5), Vector3(0, 0.55, 0), red)
	Steam.box(rack, Vector3(0.5, 0.03, 0.2), Vector3(0, 0.55, 0), red)
	var bubbles: Array = []
	for sx in [-1.0, 1.0]:
		var p := Vector3(0.78 * sx, 0.05, 0.0)
		var liquid := Steam.cyl(rack, 0.16, 0.85, p, tonic, 12)
		liquid.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		Steam.cyl(rack, 0.22, 0.95, p, glass, 14)
		Steam.cyl(rack, 0.26, 0.12, p + Vector3(0, 0.52, 0), k.brass, 14)
		Steam.cyl(rack, 0.26, 0.12, p + Vector3(0, -0.5, 0), k.brass, 14)
		Steam.cyl(rack, 0.08, 0.2, p + Vector3(0, 0.66, 0), k.copper, 8)
		for j in 3:
			var a := TAU * j / 3.0 + 0.4
			Steam.cyl(rack, 0.025, 0.95, p + Vector3(cos(a), 0, sin(a)) * 0.24, k.brass, 6)
		var bub := Steam.sphere(rack, 0.05, p + Vector3(0.05, -0.3, 0.05), Steam.glow(Color(0.85, 1.0, 0.85), 3.0))
		bubbles.append(_anim(bub, "piston", {"axis": Vector3.UP, "amp": 0.3, "speed": 2.5, "ph": sx * 1.3}))
	# Beacon on the lid.
	Steam.cyl(rack, 0.14, 0.1, Vector3(0.35, 0.6, 0.12), k.brass, 10)
	var beacon := Node3D.new()
	beacon.position = Vector3(0.35, 0.75, 0.12)
	rack.add_child(beacon)
	Steam.cyl(beacon, 0.11, 0.2, Vector3.ZERO, _std("beaconglass", Color(0.4, 1.0, 0.55), 0.0, 0.1, Color(0.45, 1.0, 0.6), 1.5), 10)
	Steam.box(beacon, Vector3(0.05, 0.16, 0.24), Vector3(0, 0, 0.06), Steam.glow(Color(0.7, 1.0, 0.75), 6.0))
	bubbles.append(_anim(beacon, "spin", {"axis": Vector3.UP, "speed": 6.0}))
	_add(parts, rack, "Chest", Vector3(0, 0.25, -0.85), Basis(), {"anim": bubbles})
	# Injector boom over the right shoulder: jointed brass arm ending in a glass syringe.
	var boom := _part(hero)
	_rod(boom, Vector3.ZERO, Vector3(0, 0.9, -0.3), 0.06, k.brass)
	Steam.sphere(boom, 0.1, Vector3(0, 0.9, -0.3), k.iron)
	_rod(boom, Vector3(0, 0.9, -0.3), Vector3(0, 1.05, 0.75), 0.05, k.brass)
	var syr := Node3D.new()
	syr.position = Vector3(0, 1.0, 0.85)
	boom.add_child(syr)
	_cyl_z(syr, 0.1, 0.5, Vector3.ZERO, glass, 10)
	_cyl_z(syr, 0.07, 0.4, Vector3.ZERO, tonic, 8)
	_cyl_z(syr, 0.012, 0.3, Vector3(0, 0, 0.4), k.steel, 4)
	_cyl_z(syr, 0.12, 0.05, Vector3(0, 0, -0.25), k.brass, 10)
	_add(parts, boom, "Chest", Vector3(-0.55, 0.45, -0.55), Basis(Vector3.RIGHT, -0.1), {"anim": [_anim(syr, "piston", {"axis": Vector3.BACK, "amp": 0.06, "speed": 3.0, "ph": 0.0})]})
	# Chest plate with a glowing green cross.
	var cross := _part(hero)
	Steam.box(cross, Vector3(0.7, 0.7, 0.1), Vector3.ZERO, k.ivory)
	Steam.box(cross, Vector3(0.76, 0.76, 0.06), Vector3(0, 0, -0.03), k.brass)
	Steam.box(cross, Vector3(0.16, 0.52, 0.06), Vector3(0, 0, 0.05), Steam.glow(Color(0.5, 1.0, 0.6), 2.4))
	Steam.box(cross, Vector3(0.52, 0.16, 0.06), Vector3(0, 0, 0.05), Steam.glow(Color(0.5, 1.0, 0.6), 2.4))
	_add(parts, cross, "Chest", Vector3(0, 0.3, 0.62))


# AEGIS — sentinel frame: wing-like projector vanes, a halo emitter on the back, a lit chest core.
static func _sentinel(hero, parts: Array, k: Dictionary) -> void:
	var cyan := Steam.glow(Color(0.2, 0.6, 1.0), 1.3)
	for side in [-1.0, 1.0]:
		var vane := _part(hero)
		Steam.box(vane, Vector3(0.5, 0.2, 0.7), Vector3.ZERO, k.iron)
		Steam.box(vane, Vector3(0.56, 0.08, 0.76), Vector3(0, 0.14, 0), k.brass)
		var fin := Steam.box(vane, Vector3(0.12, 0.95, 0.5), Vector3(0.24 * side, 0.42, -0.12), k.enamel)
		fin.rotation.z = -0.55 * side
		var edge := Steam.box(vane, Vector3(0.05, 0.9, 0.07), Vector3(0.24 * side, 0.42, 0.16), cyan)
		edge.rotation.z = -0.55 * side
		_add(parts, vane, "UpperArm.L" if side > 0 else "UpperArm.R", Vector3(0.2 * side, 0.45, 0.0))
	var halo := _part(hero)
	_arc(halo, Vector3.ZERO, 0.85, -0.35, PI + 0.35, 14, 0.14, 0.14, k.brass)
	_arc(halo, Vector3(0, 0, 0.09), 0.85, -0.25, PI + 0.25, 14, 0.05, 0.05, cyan)
	Steam.box(halo, Vector3(0.6, 0.7, 0.4), Vector3(0, -0.2, 0), k.iron)
	_add(parts, halo, "Chest", Vector3(0, 0.55, -0.75))
	var core := _part(hero)
	_cyl_z(core, 0.3, 0.12, Vector3.ZERO, k.brass, 16)
	_cyl_z(core, 0.2, 0.16, Vector3.ZERO, cyan, 16)
	_add(parts, core, "Chest", Vector3(0, 0.15, 0.68))


# LODESTONE — bulwark frame: a giant horseshoe magnet arching over the back with a floating
# armature bar and arcs between the poles, a tower shield on the left forearm, rounded pauldrons.
static func _bulwark(hero, parts: Array, k: Dictionary) -> void:
	var col: Color = k.col
	var red := Steam.metal(Color(0.62, 0.1, 0.07) if hero.team != D.TEAM_BLUE else Color(0.12, 0.26, 0.62), 0.0, 0.3, 0.0, 0.35)
	var mag := _part(hero)
	# U in the X-Y plane, opening upward; poles end above the shoulders.
	_arc(mag, Vector3(0, 0.6, 0), 0.95, PI * 1.02, PI * 1.98, 9, 0.42, 0.5, red, Vector3.RIGHT, Vector3.UP)
	for side in [-1.0, 1.0]:
		Steam.box(mag, Vector3(0.5, 0.95, 0.42), Vector3(0.95 * side, 0.95, 0), red)
		Steam.box(mag, Vector3(0.56, 0.4, 0.48), Vector3(0.95 * side, 1.62, 0), k.steel)
		Steam.box(mag, Vector3(0.6, 0.06, 0.52), Vector3(0.95 * side, 1.42, 0), k.brass)
		_rivets(mag, Vector3(0.95 * side, 0.6, 0.22), Vector3(0.95 * side, 1.3, 0.22), 3, 0.045, k.brass)
		Steam.box(mag, Vector3(0.4, 0.05, 0.36), Vector3(0.95 * side, 1.83, 0), Steam.glow(col, 3.0))
	# Copper field windings round the bottom of the U.
	for j in 5:
		var a := PI * (1.25 + j * 0.125)
		var b := Steam.band(mag, 0.3, Vector3(cos(a) * 0.95, 0.6 + sin(a) * 0.95, 0), k.copper, 0.1)
		b.basis = Basis.looking_at(Vector3(-sin(a), cos(a), 0), Vector3.BACK) * Basis(Vector3.RIGHT, PI * 0.5)
	var bar := Node3D.new()
	bar.position = Vector3(0, 2.05, 0)
	mag.add_child(bar)
	Steam.box(bar, Vector3(1.9, 0.14, 0.24), Vector3.ZERO, k.dark)
	Steam.box(bar, Vector3(0.3, 0.18, 0.28), Vector3.ZERO, k.brass)
	var arcs: Array = []
	for j in 3:
		var arc := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.05, 0.05, 1.0)
		arc.mesh = bm
		arc.material_override = Steam.glow(col.lightened(0.5), 7.0)
		arc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mag.add_child(arc)
		arcs.append(arc)
	_add(parts, mag, "Chest", Vector3(0, 0.0, -0.85), Basis(Vector3.RIGHT, -0.35),
		{"anim": [_anim(bar, "piston", {"axis": Vector3.UP, "amp": 0.08, "speed": 3.0, "ph": 0.0})], "arcs": arcs,
		"arc_tip": Vector3(-0.95, 1.85, 0), "arc_to": Vector3(0.95, 1.85, 0)})
	# Tower shield on the left forearm: iron slab, enamel face, brass rim, magnet boss.
	var sh := _part(hero)
	Steam.box(sh, Vector3(0.16, 2.0, 1.25), Vector3.ZERO, k.iron)
	Steam.box(sh, Vector3(0.06, 1.75, 1.02), Vector3(0.1, 0, 0), red)
	Steam.box(sh, Vector3(0.1, 0.08, 1.3), Vector3(0.05, 1.0, 0), k.brass)
	Steam.box(sh, Vector3(0.1, 0.08, 1.3), Vector3(0.05, -1.0, 0), k.brass)
	Steam.box(sh, Vector3(0.1, 2.05, 0.08), Vector3(0.05, 0, 0.64), k.brass)
	Steam.box(sh, Vector3(0.1, 2.05, 0.08), Vector3(0.05, 0, -0.64), k.brass)
	_rivets(sh, Vector3(0.13, 0.85, -0.5), Vector3(0.13, 0.85, 0.5), 4, 0.045, k.brass)
	_rivets(sh, Vector3(0.13, -0.85, -0.5), Vector3(0.13, -0.85, 0.5), 4, 0.045, k.brass)
	_wedge(sh, Vector3(1.25, 0.4, 0.16), Vector3(0, -1.2, 0), Vector3(PI, PI * 0.5, 0), k.iron)
	var ring := Steam.cyl(sh, 0.38, 0.12, Vector3(0.15, 0.1, 0), k.copper, 20, 0.3)
	ring.rotation.z = -PI * 0.5
	ring.name = "PartSpin"
	_cyl_x(sh, 0.14, 0.2, Vector3(0.2, 0.1, 0), Steam.glow(col, 3.0), 12)
	_add(parts, sh, "LowerArm.L", Vector3(0.35, -0.2, 0.35), Basis(Vector3.UP, -0.35), {"spin": ring})
	for side in [-1.0, 1.0]:
		var arm := "UpperArm.L" if side > 0 else "UpperArm.R"
		var pd := _part(hero)
		var dome := Steam.sphere(pd, 0.55, Vector3.ZERO, k.iron, 0.55)
		dome.scale = Vector3(1.05, 0.6, 1.1)
		Steam.band(pd, 0.56, Vector3(0, -0.02, 0), k.brass, 0.08).scale = Vector3(1.05, 1, 1.1)
		_cyl_x(pd, 0.08, 0.7, Vector3(0, 0.3, 0), red, 8)
		for j in 6:
			var a := PI * (j / 5.0)
			_rivet(pd, Vector3(cos(a) * 0.48, 0.15, sin(a) * 0.5 - 0.25), 0.05, k.brass)
		_add(parts, pd, arm, Vector3(0.1 * side, 0.35, 0.0), Basis(Vector3(0, 0, 1), -0.3 * side))


# ICEBOX — cryo frame: a frost-rimed coolant tank on the back with glowing cyan fluid and a
# turning coil, and an ice-ray emitter on the right arm: ribbed barrel, glowing crystal prism.
static func _cryo(hero, parts: Array, k: Dictionary) -> void:
	var ice := Steam.glow(Color(0.45, 0.85, 1.0), 4.0)
	var frost := _std("frost", Color(0.85, 0.94, 1.0), 0.0, 0.25, Color(0.25, 0.5, 0.7), 0.4)
	var tank := _part(hero)
	Steam.cyl(tank, 0.55, 1.5, Vector3(0, 0.3, 0), _std("cryoglass", Color(0.55, 0.85, 1.0), 0.0, 0.05, Color(0.2, 0.65, 1.0), 1.6, 0.55), 18)
	for y in [-0.35, 0.3, 0.95]:
		Steam.band(tank, 0.57, Vector3(0, y, 0), k.steel, 0.09)
	Steam.cyl(tank, 0.6, 0.18, Vector3(0, -0.5, 0), k.iron, 18)
	Steam.cyl(tank, 0.6, 0.18, Vector3(0, 1.1, 0), k.iron, 18, 0.35)
	var coil := Node3D.new()
	coil.name = "PartSpin"
	coil.position = Vector3(0, 0.35, 0)
	tank.add_child(coil)
	Steam.cyl(coil, 0.07, 1.3, Vector3.ZERO, ice, 8)
	for j in 6:
		var a := TAU * j / 6.0
		Steam.sphere(coil, 0.09, Vector3(cos(a) * 0.3, -0.55 + j * 0.22, sin(a) * 0.3), ice)
	for j in 7:   # frost crystals clinging to the cap
		var a2 := TAU * j / 7.0
		var cr := _wedge(tank, Vector3(0.14, 0.34 + 0.08 * (j % 3), 0.1), Vector3(cos(a2) * 0.4, 1.2, sin(a2) * 0.4), Vector3(0, -a2, 0.3 * cos(j)), frost)
		cr.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_gauge(tank, Vector3(0.0, 0.2, -0.56), Vector3(0, PI, 0), 0.15, k.brass, Color(0.6, 0.9, 1.0))
	_add(parts, tank, "Chest", Vector3(0, 0.2, -0.95), Basis(), {"spin": coil})
	# Ice-ray emitter on the right arm.
	var ray := _part(hero)
	_cyl_z(ray, 0.3, 0.8, Vector3(0, 0, -0.35), k.iron, 14)
	_cyl_z(ray, 0.32, 0.07, Vector3(0, 0, -0.1), k.steel, 14)
	_cyl_z(ray, 0.32, 0.07, Vector3(0, 0, -0.65), k.steel, 14)
	_cyl_z(ray, 0.17, 1.5, Vector3(0, 0, 0.7), k.dark, 12)
	for z in [0.35, 0.65, 0.95]:
		_cyl_z(ray, 0.22, 0.06, Vector3(0, 0, z), frost, 12)   # frosted cooling ribs
	_cyl_z(ray, 0.3, 0.3, Vector3(0, 0, 1.5), k.steel, 14, 0.2)
	var prism := Steam.sphere(ray, 0.16, Vector3(0, 0, 1.78), ice)
	prism.scale = Vector3(0.7, 0.7, 1.7)
	prism.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for j in 4:
		var a3 := TAU * j / 4.0 + 0.4
		var sh := _wedge(ray, Vector3(0.1, 0.1, 0.42), Vector3(cos(a3) * 0.2, sin(a3) * 0.2, 1.7), Vector3(0, 0, a3), frost)
		sh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rod(ray, Vector3(0, -0.22, -0.55), Vector3(0, -0.4, 0.3), 0.06, k.rubber)
	_rod(ray, Vector3(0, -0.4, 0.3), Vector3(0, -0.12, 1.1), 0.06, k.rubber)
	_add(parts, ray, "Chest", Vector3(-0.95, 0.05, 0.3), Basis(Vector3.RIGHT, -0.12), {"anim": [_anim(prism, "flicker", {"amp": 0.25, "speed": 9.0})]})
	# Frosted shoulder vents.
	for side in [-1.0, 1.0]:
		var vn := _part(hero)
		Steam.cyl(vn, 0.2, 0.5, Vector3.ZERO, k.iron, 10)
		Steam.cyl(vn, 0.24, 0.07, Vector3(0, 0.25, 0), frost, 10)
		_add(parts, vn, "UpperArm.L" if side > 0 else "UpperArm.R", Vector3(0.12 * side, 0.4, 0.0))


# RATTLER — gatling frame: a six-barrel rotary cannon on the right arm (the barrels spin, and
# whirl up to a blur when he fires), a riveted ammo drum on the back feeding a brass belt of rounds,
# and a rack of red-lamped cluster bombs over the left shoulder.
static func _gunner(hero, parts: Array, k: Dictionary) -> void:
	var gun := _part(hero)
	_cyl_z(gun, 0.34, 0.9, Vector3(0, 0, -0.3), k.iron, 16)            # receiver
	_cyl_z(gun, 0.37, 0.08, Vector3(0, 0, 0.12), k.brass, 16)
	_cyl_z(gun, 0.37, 0.08, Vector3(0, 0, -0.7), k.brass, 16)
	Steam.box(gun, Vector3(0.5, 0.22, 0.6), Vector3(0, 0.36, -0.35), k.enamel)  # team cowl
	Steam.box(gun, Vector3(0.12, 0.38, 0.14), Vector3(0, -0.4, -0.25), k.dark)  # grip
	var spin := Node3D.new()
	spin.name = "PartSpin"
	spin.position = Vector3(0, 0, 0.15)
	spin.rotation.x = PI * 0.5   # local Y = barrel axis (forward)
	gun.add_child(spin)
	for j in 6:
		var a := TAU * j / 6.0
		Steam.cyl(spin, 0.07, 1.9, Vector3(cos(a) * 0.17, 0.95, sin(a) * 0.17), k.steel, 8)
	Steam.cyl(spin, 0.27, 0.07, Vector3(0, 0.55, 0), k.brass, 14)       # barrel clamps
	Steam.cyl(spin, 0.27, 0.09, Vector3(0, 1.75, 0), k.brass, 14)
	Steam.cyl(spin, 0.08, 2.0, Vector3(0, 1.0, 0), k.dark, 8)          # spindle
	Steam.cyl(spin, 0.29, 0.06, Vector3(0, 1.88, 0), k.hot, 14)        # hot muzzle ring
	_add(parts, gun, "Chest", Vector3(-0.95, 0.0, 0.35), Basis(Vector3.RIGHT, -0.08), {"spin": spin})
	# Ammo drum on the back with a belt of brass rounds to the gun.
	var drum := _part(hero)
	var dr := _cyl_x(drum, 0.62, 0.7, Vector3.ZERO, k.iron, 20)
	for x in [-0.36, 0.36]:
		_cyl_x(drum, 0.65, 0.07, Vector3(x, 0, 0), k.brass, 20)
	for j2 in 10:
		var a2 := TAU * j2 / 10.0
		Steam.sphere(drum, 0.04, Vector3(0.38, cos(a2) * 0.55, sin(a2) * 0.55), k.brass)
	_cyl_x(drum, 0.3, 0.08, Vector3(0.4, 0, 0), k.enamel, 16)
	_gauge(drum, Vector3(-0.4, 0.35, -0.45), Vector3(0, -PI * 0.5, 0), 0.13, k.brass, Color(1.0, 0.6, 0.3))
	var belt_pts := [Vector3(-0.35, -0.3, 0.55), Vector3(-0.7, -0.45, 0.85), Vector3(-0.95, -0.35, 1.15), Vector3(-1.0, -0.1, 1.3)]
	for b in belt_pts.size() - 1:
		var pa: Vector3 = belt_pts[b]
		var pb: Vector3 = belt_pts[b + 1]
		for c in 4:
			var q := pa.lerp(pb, c / 4.0)
			var rnd := Steam.cyl(drum, 0.055, 0.2, q, k.brass, 6)
			rnd.rotation = Vector3(0.0, 0.0, PI * 0.5)
			Steam.box(drum, Vector3(0.24, 0.05, 0.06), q + Vector3(0, -0.06, 0), k.dark)
	dr.name = "Drum"
	_add(parts, drum, "Chest", Vector3(0.0, 0.25, -0.95))
	# Bomb rack on the left shoulder: four bombs with blinking fuse lamps.
	var rack := _part(hero)
	Steam.box(rack, Vector3(0.9, 0.12, 0.5), Vector3(0, 0, 0), k.iron)
	Steam.box(rack, Vector3(0.95, 0.06, 0.06), Vector3(0, 0.08, 0.26), k.brass)
	var lamps: Array = []
	for j3 in 4:
		var x2 := -0.33 + j3 * 0.22
		Steam.sphere(rack, 0.14, Vector3(x2, 0.2, 0), k.dark)
		Steam.cyl(rack, 0.05, 0.08, Vector3(x2, 0.36, 0), k.brass, 6)
		var lp := Steam.sphere(rack, 0.05, Vector3(x2, 0.42, 0), Steam.glow(Color(1.0, 0.15, 0.1), 6.0))
		lamps.append(_anim(lp, "flicker", {"amp": 0.6, "speed": 6.0 + j3 * 1.3}))
	_add(parts, rack, "UpperArm.L", Vector3(0.1, 0.48, -0.05), Basis(Vector3.FORWARD, 0.15), {"anim": lamps})


# TINKER — engineer frame: a tool locker on the back with a swinging crane hook, a welding torch on
# the left arm with a flickering blue flame, a rivet gun on the right and a lamp on his head.
static func _engineer(hero, parts: Array, k: Dictionary) -> void:
	var pack := _part(hero)
	Steam.box(pack, Vector3(1.1, 1.0, 0.6), Vector3(0, 0.2, 0), k.iron)
	Steam.box(pack, Vector3(1.14, 0.12, 0.64), Vector3(0, 0.72, 0), k.enamel)
	for y in [-0.05, 0.4]:
		Steam.box(pack, Vector3(1.0, 0.04, 0.05), Vector3(0, y, -0.31), k.brass)
	Steam.box(pack, Vector3(0.08, 0.7, 0.08), Vector3(-0.35, 0.95, -0.15), k.steel)   # wrench
	Steam.box(pack, Vector3(0.26, 0.12, 0.08), Vector3(-0.35, 1.32, -0.15), k.steel)
	var tank := _cyl_x(pack, 0.22, 0.9, Vector3(0, -0.45, -0.1), k.copper, 12)
	tank.name = "Tank"
	_gauge(pack, Vector3(0.35, 0.3, -0.32), Vector3(0, PI, 0), 0.12, k.brass, Color(0.6, 1.0, 0.7))
	Steam.chimney(pack, Vector3(0.38, 0.8, 0.0), 0.8, 0.1, 0.4)
	# Crane jib with a hook on a chain that swings with his movement.
	_rod(pack, Vector3(0.1, 0.75, 0.0), Vector3(0.2, 1.7, 0.6), 0.06, k.iron)
	_rod(pack, Vector3(0.2, 1.7, 0.6), Vector3(0.25, 1.65, 1.1), 0.05, k.iron)
	var swing := Node3D.new()
	swing.position = Vector3(0.25, 1.6, 1.1)
	pack.add_child(swing)
	for c in 5:
		Steam.box(swing, Vector3(0.05, 0.12, 0.05), Vector3(0, -0.1 - c * 0.13, 0), k.steel)
	Steam.box(swing, Vector3(0.06, 0.25, 0.18), Vector3(0, -0.8, 0.05), k.brass)
	_add(parts, pack, "Chest", Vector3(0, 0.15, -0.9), Basis(), {"anim": [_anim(swing, "swing", {"amp": 1.2, "speed": 0.12})]})
	# Welding torch on the left arm.
	var torch := _part(hero)
	_cyl_z(torch, 0.16, 0.7, Vector3(0, 0, 0.1), k.brass, 10)
	_cyl_z(torch, 0.08, 0.4, Vector3(0, 0, 0.6), k.steel, 8, 0.05)
	var flame := Steam.sphere(torch, 0.1, Vector3(0, 0, 0.88), Steam.glow(Color(0.45, 0.7, 1.0), 6.0))
	flame.scale = Vector3(0.6, 0.6, 1.6)
	_rod(torch, Vector3(0, -0.15, -0.2), Vector3(0, -0.35, -0.7), 0.04, k.rubber)
	_add(parts, torch, "Chest", Vector3(0.95, -0.1, 0.35), Basis(Vector3.RIGHT, -0.1), {"anim": [_anim(flame, "flicker", {"amp": 0.35, "speed": 14.0})]})
	# Rivet gun on the right arm: a fat brass air cylinder and a stubby barrel.
	var rg := _part(hero)
	_cyl_z(rg, 0.26, 0.75, Vector3(0, 0, -0.1), k.brass, 14)
	_cyl_z(rg, 0.12, 0.7, Vector3(0, 0, 0.55), k.iron, 10)
	_cyl_z(rg, 0.16, 0.1, Vector3(0, 0, 0.9), k.hot, 10)
	Steam.box(rg, Vector3(0.1, 0.32, 0.12), Vector3(0, -0.3, -0.1), k.dark)
	_add(parts, rg, "Chest", Vector3(-0.95, 0.0, 0.35), Basis(Vector3.RIGHT, -0.1))
	# Head lamp.
	var lamp := _part(hero)
	_cyl_z(lamp, 0.13, 0.18, Vector3.ZERO, k.brass, 10)
	_cyl_z(lamp, 0.1, 0.02, Vector3(0, 0, 0.1), Steam.glow(Color(1.0, 0.85, 0.5), 5.0), 10)
	_add(parts, lamp, "Head", Vector3(0.18, 0.4, 0.25))


# CHRONO — clockwork frame: a great clock face on the back with turning hands and a gear halo,
# a swinging pendulum beneath it, a wind-up key, and brass escapement wheels on both forearms.
static func _clockwork(hero, parts: Array, k: Dictionary) -> void:
	var clk := _part(hero)
	_cyl_z(clk, 0.85, 0.14, Vector3.ZERO, k.brass, 32)
	_cyl_z(clk, 0.74, 0.02, Vector3(0, 0, -0.08), k.ceramic, 32)
	for j in 12:
		var a := TAU * j / 12.0
		var long := j % 3 == 0
		Steam.box(clk, Vector3(0.05 if long else 0.03, 0.16 if long else 0.1, 0.02), Vector3(sin(a) * 0.62, cos(a) * 0.62, -0.1), k.dark).rotation.z = -a
	var hand_m := Node3D.new()
	hand_m.position = Vector3(0, 0, -0.12)
	clk.add_child(hand_m)
	Steam.box(hand_m, Vector3(0.05, 0.6, 0.02), Vector3(0, 0.27, 0), k.dark)
	var hand_h := Node3D.new()
	hand_h.position = Vector3(0, 0, -0.13)
	clk.add_child(hand_h)
	Steam.box(hand_h, Vector3(0.08, 0.4, 0.02), Vector3(0, 0.18, 0), k.dark)
	Steam.sphere(clk, 0.06, Vector3(0, 0, -0.14), k.brass)
	var halo := Node3D.new()
	clk.add_child(halo)
	for j2 in 8:
		var a2 := TAU * j2 / 8.0
		var gm := MeshInstance3D.new()
		gm.mesh = Steam.gear_mesh(0.16, 0.05, 8)
		gm.material_override = k.brass
		gm.position = Vector3(sin(a2) * 1.02, cos(a2) * 1.02, 0.02)
		gm.rotation.x = PI * 0.5
		halo.add_child(gm)
	var glow_ring := Steam.band(clk, 0.88, Vector3.ZERO, k.glow, 0.05)
	glow_ring.rotation.x = PI * 0.5
	# Pendulum hanging under the clock.
	var pend := Node3D.new()
	pend.position = Vector3(0, -0.8, -0.05)
	clk.add_child(pend)
	Steam.box(pend, Vector3(0.04, 0.8, 0.03), Vector3(0, -0.4, 0), k.brass)
	var bob := _cyl_z(pend, 0.16, 0.05, Vector3(0, -0.85, 0), k.brass, 16)
	bob.name = "Bob"
	# Wind-up key.
	var key := Node3D.new()
	key.position = Vector3(0, 0, 0.12)
	clk.add_child(key)
	_cyl_z(key, 0.05, 0.3, Vector3(0, 0, 0.12), k.brass, 8)
	Steam.box(key, Vector3(0.5, 0.16, 0.04), Vector3(0, 0, 0.3), k.brass)
	_add(parts, clk, "Chest", Vector3(0, 0.35, -0.85), Basis(), {"anim": [
		_anim(hand_m, "spin", {"speed": -1.2, "axis": Vector3.BACK}),
		_anim(hand_h, "spin", {"speed": -0.1, "axis": Vector3.BACK}),
		_anim(halo, "spin", {"speed": 0.5, "axis": Vector3.BACK}),
		_anim(key, "spin", {"speed": 1.6, "axis": Vector3.BACK}),
		_anim(pend, "flap", {"amp": 0.35, "speed": 3.2, "axis": Vector3.BACK})]})
	# Escapement wheels on the forearms.
	for side in [-1.0, 1.0]:
		var w := _part(hero)
		var wheel := Node3D.new()
		w.add_child(wheel)
		var gm2 := MeshInstance3D.new()
		gm2.mesh = Steam.gear_mesh(0.3, 0.06, 12)
		gm2.material_override = k.brass
		wheel.add_child(gm2)
		Steam.sphere(wheel, 0.07, Vector3.ZERO, k.glow)
		wheel.rotation.z = PI * 0.5
		var spinner := Node3D.new()
		spinner.name = "PartSpin"
		wheel.add_child(spinner)
		gm2.reparent(spinner, false)
		_add(parts, w, "Chest", Vector3(0.85 * side, -0.05, 0.25), Basis(), {"spin": spinner})


# BELLOWS — foundry frame: a riveted furnace boiler on the back with a glowing firebox, a pumping
# accordion bellows, a fuel hose to the flame lance with a flickering pilot flame.
static func _foundry(hero, parts: Array, k: Dictionary) -> void:
	var fur := _part(hero)
	Steam.cyl(fur, 0.6, 1.4, Vector3(0, 0.3, 0), k.iron, 18)
	for y in [-0.25, 0.3, 0.85]:
		Steam.band(fur, 0.61, Vector3(0, y, 0), k.copper, 0.09)
	Steam.cyl(fur, 0.62, 0.3, Vector3(0, 1.1, 0), k.dark, 18, 0.35)
	var ch := Steam.chimney(fur, Vector3(0.12, 1.2, 0), 1.4, 0.2, 0.75)
	ch.rotation.z = -0.08
	for j in 8:
		var a := TAU * j / 8.0
		_rivet(fur, Vector3(cos(a) * 0.6, 0.65, sin(a) * 0.6), 0.05, k.brass)
	# Firebox door on the back face, glowing through the grate.
	Steam.box(fur, Vector3(0.55, 0.5, 0.1), Vector3(0, 0.15, -0.6), k.dark)
	var fire := Steam.box(fur, Vector3(0.42, 0.34, 0.05), Vector3(0, 0.15, -0.64), k.hot)
	for j in 4:
		Steam.box(fur, Vector3(0.04, 0.38, 0.06), Vector3(-0.15 + j * 0.1, 0.15, -0.67), k.dark)
	_gauge(fur, Vector3(0.45, 0.65, -0.45), Vector3(0, PI + 0.8, 0), 0.13, k.brass, Color(1.0, 0.85, 0.55))
	# Bellows: leather accordion between two brass boards, pumping.
	var bel := Node3D.new()
	bel.position = Vector3(-0.72, 0.1, -0.1)
	fur.add_child(bel)
	Steam.box(bel, Vector3(0.06, 0.6, 0.5), Vector3(-0.0, 0, 0), k.brass)
	for j in 4:
		Steam.box(bel, Vector3(0.08, 0.5 - j * 0.03, 0.42 - j * 0.03), Vector3(-0.07 - j * 0.07, 0, 0), _std("leather", Color(0.26, 0.14, 0.07), 0.0, 0.7))
	Steam.box(bel, Vector3(0.06, 0.6, 0.5), Vector3(-0.36, 0, 0), k.brass)
	_add(parts, fur, "Chest", Vector3(-0.15, 0.2, -0.95), Basis(), {"anim": [
		_anim(bel, "throb", {"amp": 0.12, "speed": 4.0, "ph": 0.0}),
		_anim(fire, "flicker", {"amp": 0.25, "speed": 13.0})]})
	# Flame lance on the right: fuel tank, hose, nozzle with a pilot flame.
	var nz := _part(hero)
	_cyl_z(nz, 0.28, 0.7, Vector3(0, 0.0, -0.35), k.copper, 14)
	_cyl_z(nz, 0.3, 0.06, Vector3(0, 0, -0.1), k.brass, 14)
	_cyl_z(nz, 0.3, 0.06, Vector3(0, 0, -0.6), k.brass, 14)
	_cyl_z(nz, 0.15, 1.4, Vector3(0, 0, 0.6), k.iron, 12)
	for z in [0.25, 0.55, 0.85]:
		_cyl_z(nz, 0.2, 0.05, Vector3(0, 0, z), k.dark, 12)   # cooling fins
	_cyl_z(nz, 0.3, 0.4, Vector3(0, 0, 1.4), k.brass, 14, 0.17)
	_cyl_z(nz, 0.16, 0.08, Vector3(0, 0, 1.6), k.dark, 12)
	_rod(nz, Vector3(0, -0.15, -0.6), Vector3(0, -0.3, 0.3), 0.06, k.rubber)
	_rod(nz, Vector3(0, -0.3, 0.3), Vector3(0, -0.12, 1.15), 0.06, k.rubber)
	_cyl_z(nz, 0.03, 0.3, Vector3(0, -0.22, 1.55), k.steel, 6)
	var pilot := Steam.sphere(nz, 0.12, Vector3(0, -0.22, 1.75), Steam.glow(Color(1.0, 0.55, 0.12), 6.0))
	pilot.scale = Vector3(0.8, 0.8, 1.6)
	pilot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var core := Steam.sphere(pilot, 0.06, Vector3(0, 0, 0.02), Steam.glow(Color(0.5, 0.7, 1.0), 6.0))
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_add(parts, nz, "Chest", Vector3(-0.95, 0.05, 0.3), Basis(Vector3.RIGHT, -0.12), {"anim": [_anim(pilot, "flicker", {"amp": 0.35, "speed": 17.0})]})
	# Heat shield on the chest.
	var hs := _part(hero)
	_plate(hs, Vector3(1.0, 0.12, 0.75), Vector3.ZERO, k.iron, k.dark, k.copper, Vector3(PI * 0.5, 0, 0))
	for j in 3:
		Steam.box(hs, Vector3(0.7, 0.05, 0.05), Vector3(0, -0.2 + j * 0.2, 0.14), k.hot)
	_add(parts, hs, "Chest", Vector3(0.1, 0.15, 0.6))



# COIL — leyden frame: twin tesla coils on the shoulders with a glass capacitor between them.
static func _coil(hero, parts: Array, k: Dictionary) -> void:
	for side in [-1.0, 1.0]:
		var cl := _part(hero)
		Steam.cyl(cl, 0.16, 1.5, Vector3(0, 0.75, 0), k.dark, 10)
		for y in 4:
			Steam.band(cl, 0.3, Vector3(0, 0.25 + y * 0.32, 0), k.copper, 0.05)
		var tip := Steam.sphere(cl, 0.16, Vector3(0, 1.6, 0), k.glow)
		Steam.box(cl, Vector3(0.5, 0.12, 0.5), Vector3(0, -0.05, 0), k.iron)
		_add(parts, cl, "Chest", Vector3(side * 0.7, 0.9, 0.0), Basis(), {"anim": [_anim(tip, "flicker", {"amp": 0.5, "speed": 22.0})]})
	var cap := _part(hero)
	Steam.sphere(cap, 0.42, Vector3(0, 0.5, 0), k.glow)
	Steam.band(cap, 0.46, Vector3(0, 0.5, 0), k.brass, 0.06)
	Steam.cyl(cap, 0.1, 0.5, Vector3(0, 0.95, 0), k.brass, 8)
	_add(parts, cap, "Chest", Vector3(0.0, 0.3, -0.7))


# MANTLET — orrery frame: two counter-spinning rings around a violet core, and a heavy gravity gun.
static func _mantlet(hero, parts: Array, k: Dictionary) -> void:
	var core := _part(hero)
	var orb := Steam.sphere(core, 0.3, Vector3.ZERO, k.glow)
	for i in 2:
		var ring := Node3D.new()
		core.add_child(ring)
		Steam.band(ring, 0.85 + i * 0.25, Vector3.ZERO, k.brass, 0.06)
		ring.rotation.x = PI * 0.5 + i * 0.4
	_add(parts, core, "Chest", Vector3(0.0, 0.4, 0.3), Basis(), {"spin": orb})
	var gun := _part(hero)
	_cyl_z(gun, 0.28, 1.6, Vector3(0, 0, 0.6), k.iron, 12)
	_cyl_z(gun, 0.4, 0.5, Vector3(0, 0, 1.5), k.brass, 12, 0.2)
	Steam.sphere(gun, 0.2, Vector3(0, 0, 1.8), k.glow)
	_add(parts, gun, "Chest", Vector3(-0.9, 0.1, 0.2), Basis(Vector3.RIGHT, -0.1))


# HEX — censer frame: a hanging brass censer trailing green smoke and rune plates on the chest.
static func _hex(hero, parts: Array, k: Dictionary) -> void:
	var cn := _part(hero)
	Steam.cyl(cn, 0.05, 0.8, Vector3(0, 0.4, 0), k.brass, 6)
	Steam.sphere(cn, 0.32, Vector3(0, -0.1, 0), k.dark)
	Steam.band(cn, 0.34, Vector3(0, 0.05, 0), k.brass, 0.06)
	var ember := Steam.sphere(cn, 0.12, Vector3(0, -0.1, 0), k.glow)
	_add(parts, cn, "Chest", Vector3(0.5, -0.2, 0.4), Basis(), {"anim": [_anim(ember, "flicker", {"amp": 0.4, "speed": 9.0})]})
	var pl := _part(hero)
	for i in 3:
		Steam.box(pl, Vector3(0.5, 0.7, 0.06), Vector3(-0.6 + i * 0.6, 0, 0), k.enamel)
		Steam.box(pl, Vector3(0.3, 0.3, 0.04), Vector3(-0.6 + i * 0.6, 0, 0.05), k.glow)
	_add(parts, pl, "Chest", Vector3(0.0, 0.1, 0.6))


# LARK — rocket frame: a fuel tank and twin bells on the back, plus stub wings. The boots come from the feet.
static func _lark(hero, parts: Array, k: Dictionary) -> void:
	var tank := _part(hero)
	Steam.cyl(tank, 0.4, 1.1, Vector3(0, 0.2, 0), k.iron, 14)
	Steam.band(tank, 0.42, Vector3(0, 0.6, 0), k.brass, 0.07)
	Steam.sphere(tank, 0.28, Vector3(0, 0.8, 0), k.dark)
	var glow := Steam.sphere(tank, 0.1, Vector3(0, 0.2, 0.38), k.hot)
	_add(parts, tank, "Chest", Vector3(0.0, 0.3, -0.75), Basis(), {"anim": [_anim(glow, "flicker", {"amp": 0.3, "speed": 8.0})]})
	for side in [-1.0, 1.0]:
		var bell := _part(hero)
		Steam.cyl(bell, 0.28, 0.7, Vector3(0, 0.2, 0), k.iron, 12, 0.4)
		Steam.band(bell, 0.32, Vector3(0, 0.5, 0), k.brass, 0.06)
		var flame := Steam.sphere(bell, 0.12, Vector3(0, -0.2, 0), k.hot)
		_add(parts, bell, "Chest", Vector3(side * 0.55, 0.15, -0.55), Basis(), {"anim": [_anim(flame, "flicker", {"amp": 0.45, "speed": 16.0})]})
	var wing := _part(hero)
	Steam.box(wing, Vector3(2.4, 0.06, 0.7), Vector3(0, 0, 0), k.dark)
	Steam.box(wing, Vector3(2.5, 0.05, 0.1), Vector3(0, 0.05, 0.3), k.brass)
	_add(parts, wing, "Chest", Vector3(0.0, 0.7, -0.2))


# SLEDGE — forge frame: a huge sledgehammer carried at the right shoulder (glowing face, banded
# head, wrapped haft), an anvil with a banked forge fire strapped to the back, pauldrons and a bib.
static func _forge(hero, parts: Array, k: Dictionary) -> void:
	var leather := _std("leather", Color(0.26, 0.14, 0.07), 0.0, 0.7)
	var ham := _part(hero)
	Steam.cyl(ham, 0.11, 4.6, Vector3(0, 1.1, 0), k.dark, 10)                  # haft along local Y
	for j in 7:
		Steam.band(ham, 0.125, Vector3(0, -0.8 + j * 0.2, 0), leather, 0.09)
	Steam.cyl(ham, 0.17, 0.12, Vector3(0, -1.18, 0), k.brass, 10)               # butt cap
	Steam.box(ham, Vector3(1.05, 0.78, 0.78), Vector3(0, 3.1, 0), k.iron)        # head block
	Steam.box(ham, Vector3(0.18, 0.84, 0.84), Vector3(0.6, 3.1, 0), k.brass)     # strike plates
	Steam.box(ham, Vector3(0.18, 0.84, 0.84), Vector3(-0.6, 3.1, 0), k.brass)
	Steam.box(ham, Vector3(0.06, 0.6, 0.6), Vector3(0.7, 3.1, 0), k.hot)         # glowing face
	Steam.box(ham, Vector3(1.1, 0.12, 0.88), Vector3(0, 3.54, 0), k.enamel)      # team top plate
	Steam.box(ham, Vector3(1.1, 0.1, 0.84), Vector3(0, 2.68, 0), k.dark)
	for sx in [-0.3, 0.3]:
		_rivet(ham, Vector3(sx, 3.1, 0.4), 0.05, k.brass)
		_rivet(ham, Vector3(sx, 3.1, -0.4), 0.05, k.brass)
	_add(parts, ham, "Chest", Vector3(-1.05, 0.0, -0.1), Basis(Vector3.RIGHT, -1.0) * Basis(Vector3.FORWARD, 0.3), {"swing": true, "kscale": 0.58})
	# Anvil and forge fire on the back.
	var av := _part(hero)
	Steam.box(av, Vector3(0.95, 0.3, 0.6), Vector3(0, -0.4, 0), k.iron)
	Steam.box(av, Vector3(0.5, 0.36, 0.42), Vector3(0, -0.12, 0), k.dark)
	Steam.box(av, Vector3(1.25, 0.24, 0.62), Vector3(0, 0.16, 0), k.iron)
	Steam.box(av, Vector3(1.27, 0.04, 0.64), Vector3(0, 0.29, 0), k.steel)
	_wedge(av, Vector3(0.5, 0.24, 0.5), Vector3(0.85, 0.16, 0), Vector3(0, 0, -PI * 0.5), k.iron)
	var coal := Steam.box(av, Vector3(0.6, 0.12, 0.42), Vector3(-0.1, 0.4, 0), k.hot)
	Steam.band(av, 0.3, Vector3(0, -0.12, 0), k.brass, 0.05)
	var ch := Steam.chimney(av, Vector3(-0.5, 0.35, 0), 1.2, 0.14, 0.6)
	ch.rotation.z = 0.1
	_add(parts, av, "Chest", Vector3(0.0, 0.2, -0.85), Basis(), {"kscale": 0.8, "anim": [_anim(coal, "flicker", {"amp": 0.4, "speed": 11.0})]})
	# Pauldrons and a leather bib with a brass buckle.
	for side in [-1.0, 1.0]:
		var arm := "UpperArm.L" if side > 0 else "UpperArm.R"
		var pd := _part(hero)
		_plate(pd, Vector3(1.15, 0.3, 1.1), Vector3(0, 0.12, 0), k.iron, k.enamel, k.brass)
		Steam.box(pd, Vector3(1.2, 0.07, 1.15), Vector3(0, -0.04, 0), k.brass)
		for j in 3:
			Steam.cyl(pd, 0.06, 0.2, Vector3(-0.35 + j * 0.35, 0.34, 0), k.dark, 6, 0.01)   # spikes
		_add(parts, pd, arm, Vector3(0.0, 0.4, 0.0), Basis(), {"kscale": 0.5})
	var bib := _part(hero)
	Steam.box(bib, Vector3(0.95, 1.0, 0.1), Vector3.ZERO, leather)
	Steam.box(bib, Vector3(0.3, 0.3, 0.06), Vector3(0, 0.15, 0.06), k.brass)
	_rivets(bib, Vector3(-0.4, 0.45, 0.06), Vector3(0.4, 0.45, 0.06), 5, 0.03, k.brass)
	_add(parts, bib, "Chest", Vector3(0.0, 0.05, 0.62), Basis(), {"kscale": 0.8})


# HOUND — tracker frame: seeker-hook launcher with a chain drum, swept-back ears, an amber snout
# grille, a scent dish and a segmented tail antenna that wags.
static func _tracker(hero, parts: Array, k: Dictionary) -> void:
	var hk := _part(hero)
	_cyl_z(hk, 0.22, 1.7, Vector3(0, 0, 0.55), k.iron, 12)
	for z in [0.0, 0.5, 1.0]:
		_cyl_z(hk, 0.26, 0.08, Vector3(0, 0, z), k.brass, 12)
	_cyl_z(hk, 0.28, 0.25, Vector3(0, 0, 1.35), k.dark, 12)
	_wedge(hk, Vector3(0.6, 0.55, 0.12), Vector3(0, 0, 1.6), Vector3(PI * 0.5, 0, 0), k.blade)
	_wedge(hk, Vector3(0.12, 0.45, 0.4), Vector3(0, 0, 1.55), Vector3(PI * 0.5, 0, PI * 0.5), k.blade)
	var drum := _cyl_x(hk, 0.42, 0.45, Vector3(0, -0.05, -0.3), k.copper, 16)
	drum.name = "Drum"
	for x in [-0.2, 0.2]:
		_cyl_x(hk, 0.45, 0.05, Vector3(x, -0.05, -0.3), k.brass, 16)
	for j in 6:   # chain links on the drum
		var a := TAU * j / 6.0
		Steam.band(hk, 0.07, Vector3(0, -0.05 + sin(a) * 0.43, -0.3 + cos(a) * 0.43), k.steel, 0.03)
	Steam.box(hk, Vector3(0.5, 0.35, 0.7), Vector3(0, -0.32, -0.05), k.iron)
	_rivets(hk, Vector3(0.26, -0.25, -0.35), Vector3(0.26, -0.25, 0.25), 3, 0.04, k.brass)
	Steam.box(hk, Vector3(0.06, 0.08, 0.6), Vector3(0, 0.25, 0.6), k.glow)
	_add(parts, hk, "Chest", Vector3(-0.95, 0.55, 0.1), Basis(Vector3.RIGHT, -0.08))
	var mast := _part(hero)
	Steam.cyl(mast, 0.06, 1.2, Vector3(0, 0.6, 0), k.brass, 8)
	var dish := Node3D.new()
	dish.name = "PartSpin"
	dish.position = Vector3(0, 1.25, 0)
	mast.add_child(dish)
	var d := Steam.cyl(dish, 0.42, 0.08, Vector3(0, 0, 0.1), k.copper, 18, 0.12)
	d.rotation.x = PI * 0.5
	Steam.band(dish, 0.42, Vector3(0, 0, 0.13), k.brass, 0.05).rotation.x = PI * 0.5
	Steam.sphere(dish, 0.09, Vector3(0, 0, 0.35), k.glow)
	_rod(dish, Vector3(0, 0, 0.1), Vector3(0, 0, 0.32), 0.02, k.brass, 4)
	Steam.box(mast, Vector3(0.55, 0.35, 0.45), Vector3(0, 0.0, 0), k.iron)
	_add(parts, mast, "Chest", Vector3(0.45, 0.6, -0.7), Basis(), {"spin": dish})
	# Tail antenna: four segments, a glowing tip, wagging.
	var tail := _part(hero)
	var wag := Node3D.new()
	tail.add_child(wag)
	var prev := Vector3.ZERO
	for j in 4:
		var nxt := prev + Vector3(0, 0.28 - j * 0.04, -0.32)
		_rod(wag, prev, nxt, 0.07 - j * 0.012, k.iron if j % 2 == 0 else k.brass, 8)
		Steam.sphere(wag, 0.08 - j * 0.012, nxt, k.brass)
		prev = nxt
	Steam.sphere(wag, 0.1, prev + Vector3(0, 0.05, -0.05), Steam.glow(Color(1.0, 0.6, 0.2), 4.0))
	_add(parts, tail, "Chest", Vector3(0, 0.0, -0.75), Basis(), {"anim": [_anim(wag, "flap", {"axis": Vector3.UP, "amp": 0.45, "speed": 5.0, "ph": 0.0})]})
	# Head: snout grille plus two swept-back ears.
	var head := _part(hero)
	Steam.box(head, Vector3(0.62, 0.24, 0.14), Vector3(0, 0, 0.75), Steam.glow(Color(1.0, 0.6, 0.2), 3.0))
	for y in [-0.15, 0.15]:
		Steam.box(head, Vector3(0.72, 0.06, 0.18), Vector3(0, y, 0.75), k.brass)
	for side in [-1.0, 1.0]:
		var ear := _wedge(head, Vector3(0.45, 0.75, 0.08), Vector3(0.38 * side, 0.55, -0.05), Vector3(-0.6, 0, -0.25 * side), k.iron, 0.2 if side > 0 else 0.8)
		ear.name = "Ear"
		_wedge(head, Vector3(0.3, 0.5, 0.1), Vector3(0.38 * side, 0.5, -0.02), Vector3(-0.6, 0, -0.25 * side), k.enamel, 0.2 if side > 0 else 0.8)
	_add(parts, head, "Head", Vector3(0, 0.0, 0.0))
