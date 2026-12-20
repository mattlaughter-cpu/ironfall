extends RefCounted
## Victorian steampunk architecture & transit builders (procedural primitives).
## Animated bits (clock hands, flywheels, glider) are appended to `anim` as {node, kind, speed}.

const Steam = preload("res://scripts/steam.gd")
const FACADE := preload("res://shaders/facade.gdshader")
const Tex := preload("res://scripts/tex.gd")

static var _fac := {}


static func facade(kind: int, windows: float = 1.0, soot: float = 0.4, lit: float = 0.45, tint: Color = Color.WHITE) -> ShaderMaterial:
	var key := "%d|%.1f|%.2f|%.2f|%s" % [kind, windows, soot, lit, tint.to_html(false)]
	if _fac.has(key):
		return _fac[key]
	var m := ShaderMaterial.new()
	m.shader = FACADE
	m.set_shader_parameter("kind", kind)
	m.set_shader_parameter("windows", windows)
	m.set_shader_parameter("soot", soot)
	m.set_shader_parameter("lit_share", lit)
	m.set_shader_parameter("tint", tint)
	Tex.apply(m, "brk", "castle_brick_07")
	Tex.apply(m, "roof", "clay_roof_tiles_02")
	Tex.apply(m, "stn", "large_sandstone_blocks_01")
	m.set_shader_parameter("det_alb", Tex.tex("concrete_debris_diff"))
	m.set_shader_parameter("det_nor", Tex.tex("concrete_debris_nor"))
	_fac[key] = m
	return m


static func _prism(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, rot_y: float = 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var pm := PrismMesh.new()
	pm.size = size
	mi.mesh = pm
	mi.material_override = mat
	mi.position = pos
	mi.rotation.y = rot_y
	parent.add_child(mi)
	return mi


static func _cone(parent: Node3D, r: float, h: float, pos: Vector3, mat: Material, segs: int = 8) -> MeshInstance3D:
	return Steam.cyl(parent, r, h, pos + Vector3(0, h * 0.5, 0), mat, segs, 0.0)


## Gabled Victorian rowhouse block: w along local X, d deep, h to the eaves.
static func rowhouse(parent: Node3D, pos: Vector3, yaw: float, w: float, d: float, h: float, grand: float, rng: RandomNumberGenerator) -> Node3D:
	var root := Node3D.new()
	root.position = pos
	root.rotation.y = yaw
	parent.add_child(root)
	var wall_kind := 1 if rng.randf() < 0.35 + grand * 0.4 else 0
	var soot := lerpf(0.6, 0.15, grand)
	var wall := facade(wall_kind, 1.0, soot, lerpf(0.35, 0.6, grand))
	Steam.box(root, Vector3(w, h, d), Vector3(0, h * 0.5, 0), wall)
	Steam.box(root, Vector3(w + 0.3, 0.35, d + 0.3), Vector3(0, h, 0), facade(3, 0.0, soot))
	Steam.box(root, Vector3(w + 0.2, 1.0, d + 0.2), Vector3(0, 0.5, 0), facade(3, 0.0, soot))
	var roof := facade(2, 0.0, soot * 0.5)
	if rng.randf() < 0.6:
		_prism(root, Vector3(d + 0.6, h * 0.45, w + 0.4), Vector3(0, h + h * 0.225, 0), roof, PI * 0.5)
	else:
		# Mansard with dormers.
		Steam.cyl(root, (w + d) * 0.36, h * 0.35, Vector3(0, h + h * 0.175, 0), roof, 4, (w + d) * 0.26).rotation.y = PI * 0.25
		for k in int(w / 3.0):
			Steam.box(root, Vector3(1.0, 1.2, 0.8), Vector3(-w * 0.5 + 1.5 + k * 3.0, h + 0.8, d * 0.38), facade(1, 1.0, soot))
	# Chimney stacks.
	for k in rng.randi_range(1, 3):
		var cx := rng.randf_range(-w * 0.4, w * 0.4)
		Steam.box(root, Vector3(0.8, 2.4, 0.8), Vector3(cx, h + 1.6, rng.randf_range(-d * 0.2, d * 0.2)), facade(0, 0.0, 0.8))
		if rng.randf() < 0.5:
			Steam.steam(root, Vector3(cx, h + 3.0, 0), 0.35, 0.2)
	if grand > 0.5 and rng.randf() < 0.5:
		# Copper cupola.
		Steam.cyl(root, 1.0, 1.4, Vector3(0, h + h * 0.45 + 0.6, 0), Steam.copper(), 8)
		Steam.sphere(root, 1.05, Vector3(0, h + h * 0.45 + 1.4, 0), Steam.copper(), 0.8)
		Steam.cyl(root, 0.06, 1.2, Vector3(0, h + h * 0.45 + 2.6, 0), Steam.brass(), 6)
	return root


static func clock_tower(parent: Node3D, pos: Vector3, h: float, anim: Array, grand: float = 1.0) -> Node3D:
	var root := Node3D.new()
	root.position = pos
	parent.add_child(root)
	var w := 4.2
	var wall := facade(0 if grand < 0.5 else 3, 0.0, 0.35)
	Steam.box(root, Vector3(w + 1.0, 3.0, w + 1.0), Vector3(0, 1.5, 0), facade(3, 0.0, 0.3))
	Steam.box(root, Vector3(w, h, w), Vector3(0, h * 0.5, 0), wall)
	# Pilasters on the corners.
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			Steam.box(root, Vector3(0.6, h, 0.6), Vector3(sx * w * 0.5, h * 0.5, sz * w * 0.5), facade(3, 0.0, 0.3))
	# Clock stage.
	var cy := h + 2.2
	Steam.box(root, Vector3(w + 0.8, 4.4, w + 0.8), Vector3(0, cy, 0), facade(3, 0.0, 0.2))
	var face_mat := Steam.glow(Color(1.0, 0.86, 0.6), 1.8)
	for k in 4:
		var a := k * PI * 0.5
		var n := Vector3(sin(a), 0, cos(a))
		var holder := Node3D.new()
		holder.position = Vector3(0, cy, 0) + n * (w * 0.5 + 0.42)
		holder.rotation.y = a
		root.add_child(holder)
		var face := Steam.cyl(holder, 1.75, 0.12, Vector3.ZERO, face_mat, 32)
		face.rotation.x = PI * 0.5
		Steam.band(holder, 1.8, Vector3.ZERO, Steam.brass(), 0.2).rotation.x = PI * 0.5
		for t in 12:
			var ta := TAU * t / 12.0
			Steam.box(holder, Vector3(0.1, 0.32 if t % 3 == 0 else 0.18, 0.05), Vector3(sin(ta) * 1.45, cos(ta) * 1.45, 0.08), Steam.iron()).rotation.z = -ta
		for hand in [[1.0, 0.1, 1.0 / 60.0], [1.4, 0.07, 1.0]]:
			var pivot := Node3D.new()
			pivot.position = Vector3(0, 0, 0.12)
			holder.add_child(pivot)
			Steam.box(pivot, Vector3(hand[1], hand[0], 0.04), Vector3(0, hand[0] * 0.45, 0), Steam.iron())
			pivot.rotation.z = randf() * TAU
			anim.append({"node": pivot, "kind": "spin_z", "speed": -hand[2] * 0.4})
	# Light from the faces onto the square below.
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.78, 0.5)
	l.light_energy = 4.0
	l.omni_range = 20.0
	l.position = Vector3(0, cy, 0)
	root.add_child(l)
	# Belfry and spire / dome.
	var by := cy + 2.2
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			Steam.cyl(root, 0.25, 3.0, Vector3(sx * 1.6, by + 1.5, sz * 1.6), facade(3, 0.0, 0.2), 8)
	Steam.box(root, Vector3(w + 0.4, 0.5, w + 0.4), Vector3(0, by + 3.2, 0), facade(3, 0.0, 0.2))
	if grand > 0.5:
		Steam.sphere(root, 2.4, Vector3(0, by + 3.5, 0), Steam.copper(), 1.0)
		Steam.cyl(root, 0.5, 1.6, Vector3(0, by + 6.3, 0), Steam.copper(), 8)
		_cone(root, 0.6, 2.4, Vector3(0, by + 7.1, 0), Steam.brass())
	else:
		_cone(root, 3.0, 8.0, Vector3(0, by + 3.4, 0), facade(2, 0.0, 0.3), 4).rotation.y = PI * 0.25
		Steam.cyl(root, 0.05, 2.0, Vector3(0, by + 12.4, 0), Steam.brass(), 6)
	# Brass pipes snaking up one side, venting at the top.
	Steam.cyl(root, 0.32, h + 2.0, Vector3(w * 0.5 + 0.35, (h + 2.0) * 0.5, -1.0), Steam.copper(), 10)
	Steam.steam(root, Vector3(w * 0.5 + 0.35, h + 2.4, -1.0), 0.5, 0.25)
	var g := Steam.gear(root, Vector3(-w * 0.5 - 0.3, h * 0.55, 0), Vector3(0, 0, PI * 0.5), 1.4, Steam.brass(), 16)
	anim.append({"node": g, "kind": "spin_y", "speed": 0.6})
	return root


static func gothic_spire(parent: Node3D, pos: Vector3, h: float, rng: RandomNumberGenerator) -> Node3D:
	var root := Node3D.new()
	root.position = pos
	parent.add_child(root)
	var w := rng.randf_range(3.0, 5.0)
	var mat := facade(3 if rng.randf() < 0.5 else 0, 1.0, 0.5, 0.3)
	Steam.box(root, Vector3(w, h, w), Vector3(0, h * 0.5, 0), mat)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_cone(root, 0.45, 3.0, Vector3(sx * w * 0.5, h, sz * w * 0.5), facade(2, 0.0, 0.3), 6)
	_cone(root, w * 0.6, h * 0.7, Vector3(0, h, 0), facade(2, 0.0, 0.3), 8)
	return root


static func smokestack(parent: Node3D, pos: Vector3, h: float, r: float) -> Node3D:
	var root := Node3D.new()
	root.position = pos
	parent.add_child(root)
	Steam.cyl(root, r, h, Vector3(0, h * 0.5, 0), facade(0, 0.0, 0.7), 14, r * 0.75)
	for k in 3:
		Steam.band(root, r * (0.95 - k * 0.08), Vector3(0, h * (0.3 + k * 0.25), 0), Steam.iron(), 0.3)
	Steam.cyl(root, r * 0.85, 0.8, Vector3(0, h, 0), Steam.iron(), 14, r * 0.95)
	coal_smoke(root, Vector3(0, h + 0.6, 0), r)
	return root


## Thick, dark, slow coal smoke.
static func coal_smoke(parent: Node3D, pos: Vector3, width: float) -> GPUParticles3D:
	var p := Steam.steam(parent, pos, 1.3, width * 0.6, Vector3(0.25, 0, 0.1))
	p.lifetime = 7.0
	p.preprocess = 7.0
	p.amount = 22
	var pm: ParticleProcessMaterial = p.process_material
	pm.initial_velocity_min = 2.5
	pm.initial_velocity_max = 3.5
	pm.gravity = Vector3(1.2, 0.4, 0.4)
	pm.scale_min = 1.2
	pm.scale_max = 1.8
	var g := Gradient.new()
	g.set_color(0, Color(0.12, 0.1, 0.09, 0.0))
	g.add_point(0.08, Color(0.14, 0.12, 0.1, 0.75))
	g.add_point(0.6, Color(0.25, 0.22, 0.2, 0.35))
	g.set_color(g.get_point_count() - 1, Color(0.35, 0.32, 0.3, 0.0))
	var gt := GradientTexture1D.new()
	gt.gradient = g
	pm.color_ramp = gt
	p.visibility_aabb = AABB(Vector3(-30, -4, -30), Vector3(60, 50, 60))
	return p


## Brick factory hall with a sawtooth roof, iron-framed windows and smokestacks.
static func factory(parent: Node3D, pos: Vector3, yaw: float, w: float, d: float, anim: Array, rng: RandomNumberGenerator) -> Node3D:
	var root := Node3D.new()
	root.position = pos
	root.rotation.y = yaw
	parent.add_child(root)
	var h := 7.0
	Steam.box(root, Vector3(w, h, d), Vector3(0, h * 0.5, 0), facade(0, 1.0, 0.75, 0.6))
	var teeth := int(w / 4.0)
	for k in teeth:
		var x := -w * 0.5 + 2.0 + k * 4.0
		_prism(root, Vector3(4.0, 2.2, d), Vector3(x, h + 1.1, 0), facade(2, 0.0, 0.6))
		Steam.box(root, Vector3(0.1, 1.8, d * 0.9), Vector3(x + 1.9, h + 1.0, 0), Steam.glow(Color(1.0, 0.6, 0.25), 1.6))
	for k in rng.randi_range(1, 3):
		smokestack(root, Vector3(rng.randf_range(-w * 0.4, w * 0.4), 0, -d * 0.5 - 1.6), rng.randf_range(16.0, 24.0), 1.2)
	var wheel := Steam.gear(root, Vector3(w * 0.5 + 0.6, 4.0, 0), Vector3(0, 0, PI * 0.5), 2.6, Steam.iron(), 18)
	anim.append({"node": wheel, "kind": "spin_y", "speed": 0.8})
	Steam.pipe(root, root.to_global(Vector3(-w * 0.5, 5.5, d * 0.5 + 0.5)), root.to_global(Vector3(w * 0.5, 5.5, d * 0.5 + 0.5)), 0.35, Steam.copper(), Steam.brass())
	return root


static func spoked_wheel(parent: Node3D, pos: Vector3, r: float, mat: Material, spokes: int = 10) -> Node3D:
	var w := Node3D.new()
	w.position = pos
	parent.add_child(w)
	var rim := Steam.band(w, r, Vector3.ZERO, mat, r * 0.14)
	rim.rotation.z = PI * 0.5
	Steam.cyl(w, r * 0.16, r * 0.25, Vector3.ZERO, Steam.brass(), 8).rotation.z = PI * 0.5
	for k in spokes:
		var a := TAU * k / spokes
		var s := Steam.box(w, Vector3(0.05, r * 1.9, 0.05) * Vector3(1, 1, 1), Vector3.ZERO, mat)
		s.rotation.x = a
	return w


## Steam carriage: lacquered body, brass boiler at the back, tall chimney, big spoked wheels.
static func steam_carriage(parent: Node3D, pos: Vector3, yaw: float, wrecked: bool, rng: RandomNumberGenerator) -> Node3D:
	var root := Node3D.new()
	root.position = pos
	root.rotation.y = yaw
	parent.add_child(root)
	var lacquer := Steam.metal([Color(0.3, 0.07, 0.05), Color(0.08, 0.18, 0.12), Color(0.1, 0.08, 0.06)][rng.randi() % 3], 0.0, 0.5 if wrecked else 0.25, 0.0, 0.35)
	Steam.box(root, Vector3(1.9, 1.1, 2.8), Vector3(0, 1.4, 0.2), lacquer)
	Steam.box(root, Vector3(1.7, 0.9, 1.6), Vector3(0, 2.4, -0.1), lacquer)
	Steam.box(root, Vector3(1.95, 0.1, 1.8), Vector3(0, 2.9, -0.1), Steam.iron())
	Steam.cyl(root, 0.55, 1.4, Vector3(0, 1.6, -1.8), Steam.brass(1.0), 14).rotation.x = PI * 0.5
	Steam.chimney(root, Vector3(0, 2.1, -2.2), 1.4, 0.14, 0.0 if wrecked else 0.4)
	for sx in [-1.0, 1.0]:
		spoked_wheel(root, Vector3(sx * 1.05, 0.95, -1.2), 0.95, Steam.iron(), 12)
		spoked_wheel(root, Vector3(sx * 1.05, 0.65, 1.3), 0.65, Steam.iron(), 10)
	Steam.sphere(root, 0.16, Vector3(0.8, 1.9, 1.6), Steam.glow(Color(1, 0.75, 0.4), 3.0 if not wrecked else 0.0))
	Steam.sphere(root, 0.16, Vector3(-0.8, 1.9, 1.6), Steam.glow(Color(1, 0.75, 0.4), 3.0 if not wrecked else 0.0))
	if wrecked:
		root.rotation.z = rng.randf_range(-0.25, 0.25)
		if rng.randf() < 0.3:
			root.rotation.z = PI * 0.5
			root.position.y = 1.0
	return root


## Heavy steam locomotive (+ tender), optionally derailed.
static func locomotive(parent: Node3D, pos: Vector3, yaw: float, tilt: float) -> Node3D:
	var root := Node3D.new()
	root.position = pos
	root.rotation = Vector3(0, yaw, tilt)
	parent.add_child(root)
	var black := Steam.metal(Color(0.07, 0.07, 0.075), 0.0, 0.4, 1.0, 0.45)
	var red := Steam.metal(Color(0.4, 0.07, 0.05), 0.0, 0.4, 0.0, 0.5)
	Steam.box(root, Vector3(2.6, 0.5, 13.0), Vector3(0, 1.1, 0), red)
	var boiler := Steam.cyl(root, 1.3, 8.0, Vector3(0, 2.7, 1.8), black, 20)
	boiler.rotation.x = PI * 0.5
	for k in 4:
		Steam.band(root, 1.34, Vector3(0, 2.7, -1.6 + k * 2.2), Steam.brass(), 0.14).rotation.x = PI * 0.5
	var sb := Steam.cyl(root, 1.35, 0.2, Vector3(0, 2.7, 5.9), Steam.iron(), 20)
	sb.rotation.x = PI * 0.5
	Steam.sphere(root, 0.45, Vector3(0, 3.2, 6.05), Steam.glow(Color(1.0, 0.8, 0.5), 5.0))
	Steam.chimney(root, Vector3(0, 3.8, 4.8), 1.8, 0.4, 0.8)
	Steam.sphere(root, 0.6, Vector3(0, 4.0, 2.2), Steam.brass(), 0.8)
	Steam.sphere(root, 0.5, Vector3(0, 4.0, 0.2), Steam.brass(), 0.8)
	Steam.box(root, Vector3(2.8, 3.2, 2.8), Vector3(0, 3.0, -3.6), black)
	Steam.box(root, Vector3(3.0, 0.25, 3.2), Vector3(0, 4.7, -3.6), red)
	Steam.box(root, Vector3(1.4, 1.0, 0.1), Vector3(0, 3.6, -2.15), Steam.glow(Color(1.0, 0.5, 0.2), 3.0))
	var cc := _prism(root, Vector3(2.6, 1.0, 1.2), Vector3(0, 0.7, 6.8), red)
	cc.rotation.x = PI * 0.5
	for sx in [-1.0, 1.0]:
		for k in 3:
			spoked_wheel(root, Vector3(sx * 1.35, 1.0, 3.0 - k * 2.3), 1.0, red, 12)
		Steam.box(root, Vector3(0.12, 0.18, 4.8), Vector3(sx * 1.5, 1.0, 0.8), Steam.steel_mat())
	# Tender.
	Steam.box(root, Vector3(2.7, 2.4, 5.0), Vector3(0, 2.2, -8.2), red)
	Steam.box(root, Vector3(2.4, 0.6, 4.6), Vector3(0, 3.5, -8.2), Steam.metal(Color(0.04, 0.04, 0.04), 0.0, 0.9, 0.0, 0.9))
	for sx in [-1.0, 1.0]:
		for k in 2:
			spoked_wheel(root, Vector3(sx * 1.3, 0.7, -7.0 - k * 2.4), 0.7, black, 10)
	Steam.steam(root, Vector3(1.4, 1.2, 4.0), 0.8, 0.4, Vector3(1, 0, 0))
	return root


## Iron truss railings along a bridge deck between a and b (y=0), deck width w.
static func iron_bridge(parent: Node3D, a: Vector3, b: Vector3, w: float) -> void:
	var dir := (b - a).normalized()
	var side := Vector3(-dir.z, 0, dir.x)
	var length := a.distance_to(b)
	var iron := Steam.iron(1.0)
	for sgn in [-1.0, 1.0]:
		var o: Vector3 = side * sgn * (w * 0.5 + 0.3)
		Steam.pipe(parent, a + o + Vector3(0, 1.4, 0), b + o + Vector3(0, 1.4, 0), 0.12, iron, Steam.brass())
		Steam.pipe(parent, a + o + Vector3(0, 0.25, 0), b + o + Vector3(0, 0.25, 0), 0.16, iron, iron)
		var n := int(length / 1.6)
		for k in n + 1:
			var p := a.lerp(b, float(k) / n) + o
			Steam.cyl(parent, 0.07, 1.4, p + Vector3(0, 0.7, 0), iron, 6)
			if k % 4 == 0:
				Steam.cyl(parent, 0.18, 2.6, p + Vector3(0, 1.3, 0), iron, 8)
				Steam.sphere(parent, 0.22, p + Vector3(0, 2.7, 0), Steam.brass())
		# Arched girder below the deck on each side.
		var segs := 12
		for k in segs:
			var t0 := float(k) / segs
			var t1 := float(k + 1) / segs
			var y0 := -0.2 - sin(t0 * PI) * 1.6
			var y1 := -0.2 - sin(t1 * PI) * 1.6
			Steam.pipe(parent, a.lerp(b, t0) + o + Vector3(0, y0, 0), a.lerp(b, t1) + o + Vector3(0, y1, 0), 0.2, iron, iron)


## Clockwork automaton: brass body on a plinth, glowing eyes, a slowly turning key in its back.
static func automaton(parent: Node3D, pos: Vector3, yaw: float, anim: Array) -> Node3D:
	var root := Node3D.new()
	root.position = pos
	root.rotation.y = yaw
	parent.add_child(root)
	Steam.box(root, Vector3(1.6, 0.8, 1.6), Vector3(0, 0.4, 0), facade(3, 0.0, 0.2))
	Steam.cyl(root, 0.5, 1.4, Vector3(0, 1.6, 0), Steam.brass(1.0), 12, 0.65)
	Steam.cyl(root, 0.55, 0.9, Vector3(0, 2.6, 0), Steam.brass(1.0), 12, 0.4)
	Steam.sphere(root, 0.42, Vector3(0, 3.35, 0), Steam.copper())
	for sx in [-0.15, 0.15]:
		Steam.sphere(root, 0.08, Vector3(sx, 3.4, 0.36), Steam.glow(Color(1.0, 0.75, 0.35), 6.0))
	Steam.cyl(root, 0.42, 0.06, Vector3(0, 3.75, 0), Steam.iron(), 12)
	Steam.cyl(root, 0.28, 0.5, Vector3(0, 4.0, 0), Steam.iron(), 12)
	for sx in [-1.0, 1.0]:
		var arm := Steam.cyl(root, 0.12, 1.4, Vector3(sx * 0.7, 2.3, 0.1), Steam.copper(), 8)
		arm.rotation.z = sx * 0.2
	var key := Node3D.new()
	key.position = Vector3(0, 2.3, -0.6)
	root.add_child(key)
	Steam.cyl(key, 0.06, 0.4, Vector3(0, 0, -0.2), Steam.brass(), 6).rotation.x = PI * 0.5
	Steam.box(key, Vector3(0.7, 0.3, 0.06), Vector3(0, 0, -0.45), Steam.brass())
	anim.append({"node": key, "kind": "spin_zl", "speed": 1.2})
	return root


static func glider(parent: Node3D) -> Node3D:
	var root := Node3D.new()
	parent.add_child(root)
	var canvas := Steam.metal(Color(0.62, 0.52, 0.38), 0.0, 0.3, 0.0, 0.85)
	var wing := _prism(root, Vector3(9.0, 0.15, 2.2), Vector3(0, 0.6, 0), canvas)
	wing.rotation.x = PI * 0.5
	Steam.box(root, Vector3(0.12, 0.12, 4.0), Vector3(0, 0, -0.5), Steam.brass())
	Steam.box(root, Vector3(2.4, 0.08, 0.8), Vector3(0, 0, -2.4), canvas)
	Steam.sphere(root, 0.3, Vector3(0, -0.4, 0.4), Steam.iron())
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return root
