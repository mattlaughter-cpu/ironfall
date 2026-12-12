extends RefCounted
## Progressive battle damage for structures. As HP drops past 75 / 50 / 25 % the building takes
## a heavy hit: parts are blown off and tumble to the ground, scorch marks and glowing cracks
## spread over the shell, pipes rupture and vent steam, fires and black smoke start, and the
## whole structure begins to list. Small stone chips fly off on every hit.

const Steam = preload("res://scripts/steam.gd")
const Vic = preload("res://scripts/victorian.gd")

const THRESHOLDS := [0.75, 0.5, 0.25]

var s                           # the structure
var stage := 0
var root: Node3D                # damage decals live here (child of the model, so they lean with it)
var dropped: Array = []         # [{node, parent, xform}] so a respawning reactor can be rebuilt
var fires: Array = []
var shell_r := 1.4
var shell_lo := 1.0
var shell_hi := 4.5
var lean_axis := Vector3.RIGHT
var _spark_t := 0.0
var _chip_t := 0.0

static var _scorch_mat: StandardMaterial3D
static var _crack_mat: StandardMaterial3D
static var _scorch_mesh: SphereMesh
static var _crack_mesh: BoxMesh
static var _soot_tex: ImageTexture
static var _breach_tex: ImageTexture
static var _breach_glow: ImageTexture
static var _crack_tex: ImageTexture
static var _crack_glow: ImageTexture


## Soft, noisy soot splash.
static func _make_soot() -> ImageTexture:
	var n := FastNoiseLite.new()
	n.seed = 7
	n.frequency = 0.06
	n.fractal_octaves = 4
	var img := Image.create(128, 128, false, Image.FORMAT_RGBA8)
	for y in 128:
		for x in 128:
			var d := Vector2(x - 64, y - 64).length() / 64.0
			var v := n.get_noise_2d(x, y) * 0.5 + 0.5
			var a := clampf((1.0 - d) * 1.6 + (v - 0.5) * 1.4, 0.0, 1.0)
			a = smoothstep(0.15, 0.7, a) * 0.92
			img.set_pixel(x, y, Color(0.03, 0.025, 0.02, a))
	return ImageTexture.create_from_image(img)


## Shell breach: blackened jagged hole with a furnace glow inside and radiating cracks.
## Returns [albedo, emission].
static func _make_breach(cracks_only: bool) -> Array:
	var n := FastNoiseLite.new()
	n.seed = 21 if cracks_only else 13
	n.frequency = 0.09
	var img := Image.create(128, 128, false, Image.FORMAT_RGBA8)
	var em := Image.create(128, 128, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	em.fill(Color(0, 0, 0, 1))
	var hole_r := 0.0 if cracks_only else 0.32
	for y in 128:
		for x in 128:
			var p := Vector2(x - 64, y - 64) / 64.0
			var d := p.length()
			var jag := n.get_noise_2d(x, y) * 0.18
			if d < hole_r + jag:
				var glow := clampf(1.0 - d / (hole_r + 0.05), 0.0, 1.0)
				img.set_pixel(x, y, Color(0.05, 0.03, 0.02, 1.0))
				em.set_pixel(x, y, Color(1.0, 0.45, 0.12) * (0.25 + glow * 0.9))
			elif d < 0.95:
				var soot := clampf((0.95 - d) * 1.8 + jag, 0.0, 1.0) * (0.0 if cracks_only else 0.85)
				img.set_pixel(x, y, Color(0.03, 0.025, 0.02, soot))
	# Radiating cracks: random walks from the centre outwards.
	var rng := RandomNumberGenerator.new()
	rng.seed = 99 if cracks_only else 5
	for k in (9 if cracks_only else 7):
		var ang := rng.randf() * TAU
		var pos := Vector2(64, 64) + Vector2(cos(ang), sin(ang)) * (hole_r * 64.0)
		var width := 2.2
		for step in 60:
			ang += rng.randf_range(-0.5, 0.5)
			pos += Vector2(cos(ang), sin(ang)) * 1.1
			if pos.x < 1 or pos.y < 1 or pos.x > 126 or pos.y > 126:
				break
			var w := int(maxf(1.0, width))
			for oy in range(-w, w + 1):
				for ox in range(-w, w + 1):
					var q := Vector2i(int(pos.x) + ox, int(pos.y) + oy)
					if q.x < 0 or q.y < 0 or q.x > 127 or q.y > 127:
						continue
					img.set_pixel(q.x, q.y, Color(0.04, 0.02, 0.01, 1.0))
					var e := clampf(1.0 - step / 60.0, 0.15, 1.0)
					if ox == 0 and oy == 0:
						em.set_pixel(q.x, q.y, Color(1.0, 0.42, 0.1) * e)
			width = maxf(0.6, width - 0.04)
			if rng.randf() < 0.05:
				ang += rng.randf_range(-1.2, 1.2)
	return [ImageTexture.create_from_image(img), ImageTexture.create_from_image(em)]


func _init(structure) -> void:
	s = structure
	match s.skind:
		"inhib":
			shell_r = 1.78
			shell_lo = 1.2
			shell_hi = 4.0
		"nexus":
			shell_r = 3.35
			shell_lo = 2.4
			shell_hi = 5.6
		_:
			var big := 1.0 if s.skind == "outer" else 1.1
			shell_r = 1.32 * big
			shell_lo = 1.6
			shell_hi = 4.8
	var a := randf() * TAU
	lean_axis = Vector3(cos(a), 0, sin(a))
	if _scorch_mat == null:
		_scorch_mat = StandardMaterial3D.new()
		_scorch_mat.albedo_color = Color(0.035, 0.03, 0.028)
		_scorch_mat.roughness = 1.0
		_crack_mat = StandardMaterial3D.new()
		_crack_mat.albedo_color = Color(0.3, 0.1, 0.02)
		_crack_mat.emission_enabled = true
		_crack_mat.emission = Color(1.0, 0.42, 0.1)
		_crack_mat.emission_energy_multiplier = 3.5
		_scorch_mesh = SphereMesh.new()
		_scorch_mesh.radius = 0.5
		_scorch_mesh.height = 1.0
		_scorch_mesh.radial_segments = 10
		_scorch_mesh.rings = 5
		_crack_mesh = BoxMesh.new()
		_crack_mesh.size = Vector3(0.07, 1.0, 0.05)
		_soot_tex = _make_soot()
		var b := _make_breach(false)
		_breach_tex = b[0]
		_breach_glow = b[1]
		var c := _make_breach(true)
		_crack_tex = c[0]
		_crack_glow = c[1]
	root = Node3D.new()
	root.name = "Damage"
	s.model.add_child(root)


## Call after HP changes.
func update() -> void:
	if not s.alive:
		return
	var pct: float = s.hp / s.max_hp
	while stage < THRESHOLDS.size() and pct <= THRESHOLDS[stage]:
		stage += 1
		_enter_stage(stage)


## Small debris on each hit (rate-limited).
func on_hit() -> void:
	if _chip_t > 0.0 or not s.alive:
		return
	_chip_t = 0.18
	var p := _surface_point()
	s.game.fx.melee_hit(p.pos, Color(0.75, 0.62, 0.45))


func tick(delta: float) -> void:
	_chip_t = maxf(0.0, _chip_t - delta)
	if stage < 2 or not s.alive:
		return
	# Sparks spitting from the cracks.
	_spark_t -= delta
	if _spark_t <= 0.0:
		_spark_t = randf_range(0.6, 1.6) / stage
		s.game.fx.muzzle(_surface_point().pos, Color(1.0, 0.55, 0.15))


func reset() -> void:
	for c in root.get_children():
		c.queue_free()
	for f in fires:
		if is_instance_valid(f):
			f.queue_free()
	fires.clear()
	for d in dropped:
		var n: Node3D = d.node
		if is_instance_valid(n):
			n.get_parent().remove_child(n)
			(d.parent as Node).add_child(n)
			n.transform = d.xform
	dropped.clear()
	s.model.rotation = Vector3.ZERO
	stage = 0


func _surface_point(lo: float = -1.0, hi: float = -1.0) -> Dictionary:
	var a := randf() * TAU
	var n := Vector3(sin(a), 0, cos(a))
	var y := randf_range(shell_lo if lo < 0 else lo, shell_hi if hi < 0 else hi)
	var local := n * shell_r + Vector3(0, y, 0)
	return {"local": local, "n": n, "pos": s.model.to_global(local)}


func _decal(local: Vector3, normal: Vector3, size: float, albedo: Texture2D, emission: Texture2D = null, energy: float = 0.0) -> Decal:
	var d := Decal.new()
	d.texture_albedo = albedo
	if emission:
		d.texture_emission = emission
		d.emission_energy = energy
	d.size = Vector3(size, 1.2, size)
	d.upper_fade = 0.2
	d.lower_fade = 0.2
	d.normal_fade = 0.35
	d.cull_mask = 1
	# Decals project along their local -Y: point that into the surface.
	d.basis = Basis(Quaternion(Vector3.UP, normal.normalized())).rotated(normal.normalized(), randf() * TAU)
	d.position = local + normal * 0.3
	root.add_child(d)
	return d


func _scorch(count: int, size: float) -> void:
	for k in count:
		var p := _surface_point()
		_decal(p.local, p.n, randf_range(1.4, 2.4) * size, _soot_tex)
	# Soot fall-out on the ground around the base.
	for k in count / 2:
		var a := randf() * TAU
		_decal(Vector3(cos(a), 0, sin(a)) * (shell_r + randf_range(0.8, 2.5)), Vector3.UP, randf_range(2.0, 3.5) * size, _soot_tex)


func _cracks(count: int) -> void:
	for k in count:
		var p := _surface_point()
		var breach := k % 2 == 0
		_decal(p.local, p.n, randf_range(1.5, 2.3) if breach else randf_range(1.8, 2.8), _breach_tex if breach else _crack_tex, _breach_glow if breach else _crack_glow, 3.0)
	# Cracked top deck / plinth seen from the MOBA camera.
	for k in count / 2:
		var a := randf() * TAU
		var r := randf_range(0.2, shell_r * 0.9)
		var top := Vector3(cos(a) * r, shell_hi + 2.5, sin(a) * r)
		_decal(top, Vector3.UP, randf_range(1.4, 2.2), _crack_tex, _crack_glow, 2.5).size.y = 6.0


func _leak(amount: float) -> void:
	var p := _surface_point()
	Steam.steam(root, p.local + p.n * 0.1, amount, 0.15, p.n * 2.0)


## Knock `count` loose parts off the model; they tumble to the ground and stay as debris.
func _blow_off(count: int, allow_head: bool, force_largest_head: bool = false) -> void:
	var cands: Array = []
	if force_largest_head and s.head:
		# The cannon's copper dome is the most recognisable piece: make sure it goes.
		var best: MeshInstance3D = null
		var best_v := 0.0
		for mi in s.head.find_children("*", "MeshInstance3D", true, false):
			var m := mi as MeshInstance3D
			if m.mesh is SphereMesh:
				var v := (m.mesh as SphereMesh).radius
				if v > best_v:
					best_v = v
					best = m
		if best:
			cands.append(best)
	for mi in s.model.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m.get_parent() == root or root.is_ancestor_of(m) or m.mesh == null:
			continue
		if not allow_head and s.head and s.head.is_ancestor_of(m):
			continue
		var sz := m.get_aabb().size * m.scale
		var longest := maxf(sz.x, maxf(sz.y, sz.z))
		if longest < 0.25 or longest > 2.6 or m in cands:
			continue
		cands.append(m)
	var forced: Array = cands.slice(0, 1) if force_largest_head and s.head else []
	cands = cands.slice(forced.size())
	cands.shuffle()
	cands = forced + cands
	var game_root: Node = s.game
	for i in mini(count, cands.size()):
		var m: MeshInstance3D = cands[i]
		var gx := m.global_transform
		dropped.append({"node": m, "parent": m.get_parent(), "xform": m.transform})
		m.get_parent().remove_child(m)
		game_root.add_child(m)
		m.global_transform = gx
		var out := Vector3(gx.origin.x - s.global_position.x, 0, gx.origin.z - s.global_position.z)
		out = out.normalized() if out.length() > 0.1 else Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)).normalized()
		var land := Vector3(gx.origin.x, 0.25, gx.origin.z) + out * randf_range(1.8, 4.5)
		var peak := gx.origin.lerp(land, 0.4) + Vector3(0, randf_range(0.8, 2.0), 0)
		var tw := m.create_tween()
		tw.set_parallel(true)
		tw.tween_method(func(t: float):
			if is_instance_valid(m):
				var q0 := gx.origin.lerp(peak, t)
				var q1 := peak.lerp(land, t)
				m.global_position = q0.lerp(q1, t), 0.0, 1.0, randf_range(0.55, 0.85)).set_ease(Tween.EASE_IN)
		tw.tween_property(m, "rotation", m.rotation + Vector3(randf_range(-2.5, 2.5), randf_range(-2, 2), randf_range(-2.5, 2.5)), 0.8)
		s.game.fx.explosion(gx.origin, 0.8, Color(1.0, 0.6, 0.3))


func _enter_stage(k: int) -> void:
	var p := _surface_point()
	s.game.fx.explosion(p.pos, 1.6 + k * 0.4, Color(1.0, 0.58, 0.25))
	s.game.shake(0.12 + k * 0.05)
	match k:
		1:
			_scorch(3, 0.9)
			_cracks(2)
			_leak(0.5)
			_blow_off(3, false)
		2:
			_scorch(4, 1.1)
			_cracks(4)
			_leak(0.8)
			_blow_off(4, false)
			var smoke := Vic.coal_smoke(root, Vector3(0, shell_hi + 0.6, 0) + lean_axis * shell_r * 0.4, 0.7)
			smoke.amount = 14
			if s.game.map:
				fires.append(s.game.map.make_fire(s.model.to_global(Vector3(0, shell_lo + 0.3, 0) + lean_axis * shell_r), 0.7, false))
			var tw: Tween = s.model.create_tween()
			tw.tween_property(s.model, "rotation", Vector3(lean_axis.z, 0, -lean_axis.x) * 0.05, 0.4).set_trans(Tween.TRANS_BACK)
		3:
			_scorch(5, 1.3)
			_cracks(5)
			_leak(1.1)
			_blow_off(5, true, true)
			if s.game.map:
				fires.append(s.game.map.make_fire(s.model.to_global(Vector3(0, shell_hi, 0)), 1.0, true))
			var tw: Tween = s.model.create_tween()
			tw.tween_property(s.model, "rotation", Vector3(lean_axis.z, 0, -lean_axis.x) * 0.11, 0.5).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	s.collect_flash_meshes()
