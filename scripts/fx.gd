extends Node3D
## Visual effects: explosions, shockwaves, muzzle flashes, slashes, telegraphs, recall beams,
## floating combat text. Everything is fire-and-forget and frees itself.

const D = preload("res://scripts/data.gd")
const FIRE_SHADER := preload("res://shaders/fire.gdshader")
const SMOKE_SHADER := preload("res://shaders/smoke.gdshader")
const RING_SHADER := preload("res://shaders/ring.gdshader")

var game: Node
var _spark_mesh: QuadMesh
var _smoke_mesh: QuadMesh
var _fire_mesh: QuadMesh
var _recall := {}


func _ready() -> void:
	_spark_mesh = _pmesh(FIRE_SHADER, 0.35)
	_fire_mesh = _pmesh(FIRE_SHADER, 1.8)
	_smoke_mesh = _pmesh(SMOKE_SHADER, 3.0)


func _pmesh(shader: Shader, size: float) -> QuadMesh:
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	var m := ShaderMaterial.new()
	m.shader = shader
	q.material = m
	return q


func _life(n: Node, t: float) -> void:
	get_tree().create_timer(t).timeout.connect(n.queue_free)


func _burst(pos: Vector3, mesh: Mesh, amount: int, lifetime: float, vel: Vector2, spread: float, col_start: Color, col_end: Color, scale_range: Vector2, gravity: Vector3 = Vector3(0, -9, 0), radius: float = 0.3) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 0.95
	p.amount = amount
	p.lifetime = lifetime
	p.draw_pass_1 = mesh
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	m.emission_sphere_radius = radius
	m.direction = Vector3.UP
	m.spread = spread
	m.initial_velocity_min = vel.x
	m.initial_velocity_max = vel.y
	m.gravity = gravity
	m.damping_min = 1.0
	m.damping_max = 3.0
	m.scale_min = scale_range.x
	m.scale_max = scale_range.y
	var g := Gradient.new()
	g.set_color(0, col_start)
	g.set_color(1, col_end)
	var gt := GradientTexture1D.new()
	gt.gradient = g
	m.color_ramp = gt
	p.process_material = m
	p.position = pos
	p.visibility_aabb = AABB(Vector3(-15, -5, -15), Vector3(30, 30, 30))
	add_child(p)
	p.emitting = true
	_life(p, lifetime + 0.5)
	return p


func _flash_light(pos: Vector3, col: Color, energy: float, rng: float, t: float) -> void:
	var l := OmniLight3D.new()
	l.light_color = col
	l.light_energy = energy
	l.omni_range = rng
	l.position = pos
	add_child(l)
	var tw := create_tween()
	tw.tween_property(l, "light_energy", 0.0, t)
	tw.tween_callback(l.queue_free)


func _snd(group: String, pos: Vector3, vol: float = 0.0, pitch: float = 1.0) -> void:
	if game and game.get("sfx"):
		game.sfx.at(group, pos, vol, pitch)


## --- Icebox ------------------------------------------------------------------------------------

func _ice_mat(alpha: float = 0.55, glow: float = 0.9) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.62, 0.86, 1.0, alpha)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = 0.05
	m.metallic = 0.2
	m.emission_enabled = true
	m.emission = Color(0.3, 0.7, 1.0)
	m.emission_energy_multiplier = glow
	return m


## A freezing beam from the hero's emitter along `dir` for `dur` seconds, with drifting ice dust.
func ice_ray(hero, dir: Vector3, reach: float, dur: float) -> void:
	var origin: Vector3 = hero.global_position + Vector3(0, 1.9, 0) + dir * 1.5
	var beam := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = Vector3(0.5, 0.5, 1.0)
	beam.mesh = b
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(0.75, 0.95, 1.0, 0.85)
	m.emission_enabled = true
	m.emission = Color(0.3, 0.8, 1.0)
	m.emission_energy_multiplier = 6.0
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	beam.material_override = m
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(beam)
	beam.global_position = origin + dir * reach * 0.5
	beam.look_at(origin + dir * reach, Vector3.UP)
	beam.scale = Vector3(1, 1, reach)
	var tw := create_tween()
	tw.tween_method(func(t: float):
		if not is_instance_valid(beam):
			return
		var w := 1.0 + 0.25 * sin(t * 90.0)
		beam.scale = Vector3(w * (1.0 - t * 0.5), w * (1.0 - t * 0.5), reach)
		if is_instance_valid(hero):
			var o2: Vector3 = hero.global_position + Vector3(0, 1.9, 0) + dir * 1.5
			beam.global_position = o2 + dir * reach * 0.5, 0.0, 1.0, dur)
	tw.tween_property(m, "albedo_color:a", 0.0, 0.25)
	tw.tween_callback(beam.queue_free)
	var p := GPUParticles3D.new()
	p.amount = 80
	p.lifetime = 0.7
	p.local_coords = false
	p.draw_pass_1 = _spark_mesh
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(0.4, 0.4, reach * 0.5)
	pm.direction = Vector3(0, 0.4, 0)
	pm.spread = 80.0
	pm.initial_velocity_min = 0.5
	pm.initial_velocity_max = 2.5
	pm.gravity = Vector3(0, -2.0, 0)
	pm.scale_min = 0.8
	pm.scale_max = 1.8
	var gr := Gradient.new()
	gr.set_color(0, Color(0.85, 0.97, 1.0, 1))
	gr.set_color(1, Color(0.3, 0.7, 1.0, 0))
	var gt := GradientTexture1D.new()
	gt.gradient = gr
	pm.color_ramp = gt
	p.process_material = pm
	p.visibility_aabb = AABB(Vector3(-30, -5, -30), Vector3(60, 30, 60))
	add_child(p)
	p.global_position = origin + dir * reach * 0.5
	p.look_at(origin + dir * reach, Vector3.UP)
	p.emitting = true
	get_tree().create_timer(dur).timeout.connect(func():
		if is_instance_valid(p):
			p.emitting = false)
	_life(p, dur + 1.0)
	var light := OmniLight3D.new()
	light.light_color = Color(0.45, 0.8, 1.0)
	light.light_energy = 4.0
	light.omni_range = reach * 0.7
	add_child(light)
	light.global_position = origin + dir * reach * 0.4
	var lt := create_tween()
	lt.tween_property(light, "light_energy", 0.0, dur + 0.2)
	_life(light, dur + 0.4)


func frost_hit(pos: Vector3) -> void:
	_burst(pos, _spark_mesh, 10, 0.5, Vector2(2, 6), 180, Color(0.85, 0.97, 1.0, 1), Color(0.3, 0.7, 1.0, 0), Vector2(0.6, 1.2), Vector3(0, -6, 0), 0.4)


## The drifting iceberg: a cluster of translucent crystal prisms with a glowing core.
func make_iceberg(pos: Vector3) -> Node3D:
	var root := Node3D.new()
	add_child(root)
	root.global_position = Vector3(pos.x, 0, pos.z)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var m := _ice_mat(0.7, 0.8)
	for i in 9:
		var mi := MeshInstance3D.new()
		var pr := PrismMesh.new()
		var w := rng.randf_range(1.2, 2.3)
		pr.size = Vector3(w, rng.randf_range(2.4, 4.8) if i > 0 else 5.6, w * 0.8)
		mi.mesh = pr
		mi.material_override = m
		var a := TAU * i / 9.0
		var rr := 0.0 if i == 0 else rng.randf_range(1.0, 2.0)
		mi.position = Vector3(cos(a) * rr, pr.size.y * 0.5 - 0.3, sin(a) * rr)
		mi.rotation = Vector3(rng.randf_range(-0.35, 0.35), rng.randf() * TAU, rng.randf_range(-0.35, 0.35))
		root.add_child(mi)
	var core := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 1.2
	sm.height = 2.4
	core.mesh = sm
	core.position = Vector3(0, 2.0, 0)
	var cm := StandardMaterial3D.new()
	cm.albedo_color = Color(0.7, 0.95, 1.0)
	cm.emission_enabled = true
	cm.emission = Color(0.3, 0.8, 1.0)
	cm.emission_energy_multiplier = 3.0
	core.material_override = cm
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(core)
	var l := OmniLight3D.new()
	l.light_color = Color(0.5, 0.85, 1.0)
	l.light_energy = 3.0
	l.omni_range = 12.0
	l.position = Vector3(0, 2.5, 0)
	root.add_child(l)
	var cold := GPUParticles3D.new()
	cold.amount = 40
	cold.lifetime = 1.4
	cold.local_coords = false
	cold.draw_pass_1 = _smoke_mesh
	var cp := ParticleProcessMaterial.new()
	cp.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	cp.emission_sphere_radius = 2.0
	cp.direction = Vector3(0, 0.3, 0)
	cp.spread = 90.0
	cp.initial_velocity_min = 0.3
	cp.initial_velocity_max = 1.5
	cp.gravity = Vector3(0, -0.5, 0)
	cp.scale_min = 0.5
	cp.scale_max = 1.0
	var gr := Gradient.new()
	gr.set_color(0, Color(0.75, 0.92, 1.0, 0.45))
	gr.set_color(1, Color(0.75, 0.92, 1.0, 0.0))
	var gt := GradientTexture1D.new()
	gt.gradient = gr
	cp.color_ramp = gt
	cold.process_material = cp
	cold.visibility_aabb = AABB(Vector3(-20, -5, -20), Vector3(40, 30, 40))
	cold.position = Vector3(0, 1.5, 0)
	root.add_child(cold)
	return root


func iceberg_burst(pos: Vector3, radius: float) -> void:
	var col := Color(0.55, 0.85, 1.0)
	_snd("explode_big", pos, 1.0, 1.3)
	_burst(pos + Vector3(0, 1.5, 0), _spark_mesh, 90, 1.1, Vector2(8, 22), 85, Color(0.9, 0.98, 1.0, 1), Color(0.35, 0.7, 1.0, 0), Vector2(1.0, 2.2), Vector3(0, -16, 0), 1.5)
	_burst(pos + Vector3(0, 0.5, 0), _smoke_mesh, 14, 2.4, Vector2(2, 6), 70, Color(0.8, 0.93, 1.0, 0.6), Color(0.7, 0.85, 1.0, 0), Vector2(1.2, 2.4), Vector3(0, 0.5, 0), 2.0)
	_flash_light(pos + Vector3(0, 2, 0), col, 10.0, radius * 1.3, 0.6)
	shockwave(pos, radius, col)
	telegraph(pos, radius, 0.9, col)


## A shell of ice around a frozen unit for `dur` seconds.
func ice_block(unit, dur: float) -> void:
	if not is_instance_valid(unit):
		return
	var mi := MeshInstance3D.new()
	var bx := BoxMesh.new()
	var w := maxf(unit.radius * 2.0, 1.6)
	var h := maxf(unit.height, 2.6)
	bx.size = Vector3(w, h, w)
	mi.mesh = bx
	mi.material_override = _ice_mat(0.5, 0.7)
	mi.position = Vector3(0, h * 0.5, 0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	unit.add_child(mi)
	mi.scale = Vector3(0.4, 0.4, 0.4)
	var tw := create_tween()
	tw.tween_property(mi, "scale", Vector3.ONE, 0.15)
	tw.tween_interval(maxf(0.1, dur - 0.5))
	tw.tween_property(mi, "scale", Vector3(1.15, 1.15, 1.15), 0.25)
	tw.tween_callback(func():
		if is_instance_valid(mi):
			frost_hit(mi.global_position)
			mi.queue_free())


## A continuous jet of fire from a hero's nozzle along `dir`; lasts `dur` seconds.
func flame_jet(hero, dir: Vector3, reach: float, dur: float) -> void:
	var origin: Vector3 = hero.global_position + Vector3(0, 1.9, 0) + dir * 1.5
	var life := 0.55
	var speed := reach / life
	for layer in 3:
		var p := GPUParticles3D.new()
		p.amount = 120 if layer < 2 else 50
		p.lifetime = life
		p.explosiveness = 0.0
		p.local_coords = false
		p.draw_pass_1 = _fire_mesh if layer < 2 else (_spark_mesh)
		var m := ParticleProcessMaterial.new()
		m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		m.emission_sphere_radius = 0.25
		m.direction = dir
		m.spread = 11.0 + layer * 5.0
		m.initial_velocity_min = speed * 0.7
		m.initial_velocity_max = speed * 1.1
		m.gravity = Vector3(0, 2.5, 0)
		m.damping_min = 0.0
		m.damping_max = 2.0
		m.scale_min = 0.8 if layer < 2 else 0.9
		m.scale_max = 1.5 if layer < 2 else 1.6
		var gr := Gradient.new()
		gr.set_color(0, Color(1, 0.6, 0.15, 1) if layer == 1 else Color(0.95, 0.3, 0.05, 1))
		gr.set_color(1, Color(0.7, 0.12, 0.02, 0))
		var gt := GradientTexture1D.new()
		gt.gradient = gr
		m.color_ramp = gt
		var sc := Curve.new()
		sc.add_point(Vector2(0, 0.35))
		sc.add_point(Vector2(1, 1.3))
		var sct := CurveTexture.new()
		sct.curve = sc
		m.scale_curve = sct
		p.process_material = m
		p.visibility_aabb = AABB(Vector3(-20, -5, -20), Vector3(40, 30, 40))
		p.position = origin
		add_child(p)
		p.emitting = true
		var tw := create_tween()
		tw.set_loops(int(dur / 0.05))
		tw.tween_callback(func():
			if is_instance_valid(p) and is_instance_valid(hero):
				p.global_position = hero.global_position + Vector3(0, 1.9, 0) + dir * 1.5).set_delay(0.05)
		get_tree().create_timer(dur).timeout.connect(func():
			if is_instance_valid(p):
				p.emitting = false)
		_life(p, dur + life + 0.3)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.55, 0.2)
	light.light_energy = 5.0
	light.omni_range = reach * 0.8
	light.position = origin + dir * reach * 0.4
	add_child(light)
	var lt := create_tween()
	lt.tween_property(light, "light_energy", 0.0, dur + 0.2)
	_life(light, dur + 0.4)
	_snd("explode", origin, -8.0, 0.55)


func explosion(pos: Vector3, size: float, col: Color) -> void:
	if size >= 3.5:
		_snd("explode_big", pos, 2.0, 0.9)
		_snd("explode", pos, -2.0, 0.7)
	elif size >= 1.6:
		_snd("explode", pos, -4.0, 1.05 - size * 0.05)
	else:
		_snd("explode", pos, -13.0, 1.25)
	_burst(pos, _fire_mesh, int(14 + size * 6), 0.7, Vector2(2, 7) * sqrt(size), 180, Color(1, 0.85, 0.5, 1), Color(0.6, 0.15, 0.02, 0), Vector2(0.5, 1.2) * sqrt(size), Vector3(0, 2, 0), 0.4 * size)
	_burst(pos, _spark_mesh, int(10 + size * 6), 0.9, Vector2(6, 14), 70, Color(1, 0.9, 0.6, 1), Color(1, 0.4, 0.1, 0), Vector2(0.6, 1.2), Vector3(0, -18, 0))
	_burst(pos + Vector3(0, 0.5, 0), _smoke_mesh, int(4 + size * 2), 2.2, Vector2(1, 3), 60, Color(0.15, 0.13, 0.12, 0.7), Color(0.3, 0.29, 0.28, 0), Vector2(0.6, 1.4) * sqrt(size), Vector3(0, 1, 0), 0.5 * size)
	_flash_light(pos + Vector3(0, 1, 0), Color(1.0, 0.6, 0.3).lerp(col, 0.3), 4.0 * size, 6.0 + size * 3.0, 0.35)


func melee_hit(pos: Vector3, col: Color) -> void:
	_snd("hit_light", pos, -12.0)
	_burst(pos, _spark_mesh, 10, 0.35, Vector2(5, 10), 80, Color(1, 0.95, 0.7, 1), Color(col.r, col.g, col.b, 0), Vector2(0.5, 1.0), Vector3(0, -15, 0))


func muzzle(pos: Vector3, col: Color) -> void:
	_burst(pos, _spark_mesh, 6, 0.2, Vector2(3, 6), 40, Color(1, 1, 0.9, 1), Color(col.r, col.g, col.b, 0), Vector2(1.0, 2.0), Vector3.ZERO)
	_burst(pos, _smoke_mesh, 3, 1.1, Vector2(0.5, 1.5), 50, Color(0.9, 0.88, 0.85, 0.35), Color(0.8, 0.78, 0.75, 0), Vector2(0.3, 0.55), Vector3(0, 1.2, 0), 0.2)
	_flash_light(pos, col, 3.0, 6.0, 0.12)


## Hit effect for a styled projectile. `big` marks ability shots, `landed` a round that hit the ground
## rather than a unit. Quiet for minion bolts so a wave doesn't roar.
func proj_impact(style: String, pos: Vector3, col: Color, big: bool, _dir: Vector3, landed: bool) -> void:
	match style:
		"minion", "bolt":
			_snd("beam_hit", pos, -19.0 if style == "minion" else -9.0, 1.25 if style == "minion" else 1.1)
			_burst(pos, _spark_mesh, 6, 0.3, Vector2(4, 8), 70, Color(1, 0.95, 0.75, 1), Color(col.r, col.g, col.b, 0), Vector2(0.4, 0.9), Vector3(0, -12, 0))
		"tracer":
			_snd("clang", pos, -11.0, 1.5)
			_burst(pos, _spark_mesh, 8, 0.25, Vector2(6, 12), 40, Color(1, 0.9, 0.6, 1), Color(1, 0.5, 0.2, 0), Vector2(0.4, 0.8), Vector3(0, -6, 0))
			_flash_light(pos, Color(1.0, 0.8, 0.5), 2.0, 4.0, 0.08)
		"tesla":
			_snd("zap", pos, -9.0 if big else -13.0, 1.1)
			_snd("tesla", pos, -6.0 if big else -11.0, 1.2)
			_burst(pos, _spark_mesh, 16 if big else 10, 0.4, Vector2(6, 13), 180, Color(0.85, 0.95, 1, 1), Color(col.r, col.g, col.b, 0), Vector2(0.6, 1.3), Vector3(0, -4, 0))
			_flash_light(pos, col, 4.0, 6.0, 0.15)
		"cannonball", "shell":
			_snd("cannon", pos, -9.0 if style == "shell" else -6.0, 1.2)
			_burst(pos, _smoke_mesh, 5, 1.6, Vector2(1, 2.5), 70, Color(0.2, 0.18, 0.16, 0.7), Color(0.35, 0.33, 0.3, 0), Vector2(0.6, 1.2), Vector3(0, 1.5, 0), 0.4)
			_burst(pos, _spark_mesh, 8, 0.5, Vector2(3, 7), 90, Color(0.6, 0.55, 0.5, 1), Color(0.3, 0.28, 0.25, 0), Vector2(0.5, 1.0), Vector3(0, -10, 0))
		"harpoon":
			_snd("clang", pos, -8.0, 1.1)
			_burst(pos, _spark_mesh, 7, 0.3, Vector2(4, 9), 50, Color(1, 0.85, 0.5, 1), Color(0.7, 0.5, 0.2, 0), Vector2(0.4, 0.9), Vector3(0, -8, 0))
		"syringe":
			_snd("glass", pos, -10.0, 1.3)
			_burst(pos, _spark_mesh, 9, 0.45, Vector2(2, 5), 140, Color(0.6, 1.0, 0.7, 0.9), Color(0.3, 0.8, 0.4, 0), Vector2(0.5, 1.1), Vector3(0, -6, 0))
		"slag":
			_snd("explode", pos, -12.0, 1.3)
			_burst(pos, _fire_mesh, 8, 0.6, Vector2(2, 5), 120, Color(1, 0.6, 0.2, 1), Color(0.5, 0.1, 0.0, 0), Vector2(0.5, 1.0), Vector3(0, 2, 0), 0.3)
			_flash_light(pos, Color(1.0, 0.45, 0.1), 3.0, 5.0, 0.18)
		"lance":
			_snd("beam_hit", pos, -4.0, 0.9)
			_burst(pos, _spark_mesh, 14, 0.4, Vector2(6, 12), 120, col.lightened(0.4), Color(col.r, col.g, col.b, 0), Vector2(0.6, 1.2), Vector3(0, -4, 0))
			_flash_light(pos, col, 4.5, 7.0, 0.16)
		_:
			melee_hit(pos, col)
	if landed and style in ["cannonball", "shell", "slag"]:
		shockwave(pos, 2.2, col)


func slash(pos: Vector3, col: Color) -> void:
	_snd("blade", pos, -3.0)
	_snd("metal", pos, -3.0, 1.0)
	var p := pos + Vector3(0, 1.4, 0)
	var arc := MeshInstance3D.new()
	var tor := TorusMesh.new()
	tor.inner_radius = 1.6
	tor.outer_radius = 1.85
	arc.mesh = tor
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = col.lightened(0.4)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = 5.0
	arc.material_override = m
	arc.position = p
	arc.rotation = Vector3(randf_range(-0.8, 0.8), randf() * TAU, randf_range(-0.4, 0.4))
	arc.scale = Vector3(1, 0.15, 1)
	add_child(arc)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(arc, "scale", Vector3(1.6, 0.05, 1.6), 0.25)
	tw.tween_property(m, "albedo_color:a", 0.0, 0.25)
	tw.chain().tween_callback(arc.queue_free)
	melee_hit(pos + Vector3(0, 1, 0), col)


func _ground_ring(pos: Vector3, radius: float, col: Color, thickness: float = 0.1, fill: float = 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.orientation = PlaneMesh.FACE_Y
	q.size = Vector2(radius * 2, radius * 2)
	mi.mesh = q
	var m := ShaderMaterial.new()
	m.shader = RING_SHADER
	m.set_shader_parameter("color", col)
	m.set_shader_parameter("thickness", thickness)
	m.set_shader_parameter("fill", fill)
	mi.material_override = m
	mi.position = pos + Vector3(0, 0.2, 0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


func shockwave(pos: Vector3, radius: float, col: Color) -> void:
	var r := _ground_ring(pos, radius, Color(col.r, col.g, col.b, 1.0), 0.25, 0.15)
	r.scale = Vector3(0.1, 1, 0.1)
	var m: ShaderMaterial = r.material_override
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(r, "scale", Vector3.ONE, 0.3).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_method(func(a): m.set_shader_parameter("color", Color(col.r, col.g, col.b, a)), 1.0, 0.0, 0.45)
	tw.chain().tween_callback(r.queue_free)
	_burst(pos + Vector3(0, 0.3, 0), _smoke_mesh, 10, 1.2, Vector2(4, 8) * sqrt(radius / 5.0), 85, Color(0.35, 0.32, 0.3, 0.6), Color(0.35, 0.32, 0.3, 0), Vector2(0.5, 1.0), Vector3(0, 0.5, 0), radius * 0.3)


func telegraph(pos: Vector3, radius: float, t: float, col: Color) -> void:
	var r := _ground_ring(pos, radius, Color(col.r, col.g, col.b, 0.9), 0.06, 0.25)
	var m: ShaderMaterial = r.material_override
	m.set_shader_parameter("pulse", 0.4)
	_life(r, t)


func thruster_trail(hero, col: Color) -> void:
	var p := GPUParticles3D.new()
	p.amount = 30
	p.lifetime = 0.5
	p.draw_pass_1 = _fire_mesh
	var m := ParticleProcessMaterial.new()
	m.direction = Vector3.UP
	m.spread = 30
	m.initial_velocity_min = 1
	m.initial_velocity_max = 3
	m.gravity = Vector3.ZERO
	m.scale_min = 0.3
	m.scale_max = 0.6
	var g := Gradient.new()
	g.set_color(0, Color(col.r, col.g, col.b, 0.9).lightened(0.3))
	g.set_color(1, Color(col.r, col.g, col.b, 0))
	var gt := GradientTexture1D.new()
	gt.gradient = g
	m.color_ramp = gt
	p.process_material = m
	p.local_coords = false
	p.position.y = 1.2
	hero.add_child(p)
	_life(p, 0.8)


func shield_bubble(hero, t: float, col: Color) -> void:
	var mi := MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = 2.2
	s.height = 4.4
	mi.mesh = s
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(col.r, col.g, col.b, 0.12)
	m.rim_enabled = true
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = 0.6
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = m
	mi.position.y = 1.6
	hero.add_child(mi)
	var tw := create_tween()
	tw.tween_interval(maxf(0.0, t - 0.3))
	tw.tween_property(m, "albedo_color:a", 0.0, 0.3)
	tw.tween_callback(mi.queue_free)


func haste(hero, t: float, col: Color) -> void:
	var p := GPUParticles3D.new()
	p.amount = 24
	p.lifetime = 0.4
	p.draw_pass_1 = _spark_mesh
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	m.emission_sphere_radius = 0.8
	m.gravity = Vector3(0, 2, 0)
	m.color = col.lightened(0.3)
	p.process_material = m
	p.local_coords = false
	p.position.y = 1.0
	hero.add_child(p)
	_life(p, t)


func blink(pos: Vector3, col: Color) -> void:
	_snd("steam", pos, -7.0, 1.35)
	_burst(pos + Vector3(0, 1.4, 0), _spark_mesh, 30, 0.5, Vector2(3, 8), 180, Color(1, 1, 1, 1), Color(col.r, col.g, col.b, 0), Vector2(0.8, 1.6), Vector3.ZERO, 0.8)
	_flash_light(pos + Vector3(0, 1.5, 0), col, 5.0, 8.0, 0.25)


func make_fire_at(pos: Vector3) -> void:
	if game and game.map:
		game.map.make_fire(pos, 1.1, true)


func recall_start(hero) -> void:
	recall_cancel(hero)
	if game and game.get("sfx"):
		game.sfx.attach_loop(hero, "loop_recall", -6.0, "recall")
		game.sfx.set_loop_level(hero, 1.0, "recall")
	var col: Color = D.TEAM_COLORS[hero.team].lightened(0.3)
	var beam := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = 1.4
	c.bottom_radius = 1.4
	c.height = 30.0
	beam.mesh = c
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(col.r, col.g, col.b, 0.0)
	m.emission_enabled = true
	m.emission = col
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	beam.material_override = m
	beam.position.y = 15.0
	hero.add_child(beam)
	var tw := create_tween()
	tw.tween_property(m, "albedo_color:a", 0.35, 6.0)
	_recall[hero] = beam


func recall_cancel(hero) -> void:
	if game and game.get("sfx"):
		game.sfx.detach_loop(hero, "recall")
	if _recall.has(hero):
		var b = _recall[hero]
		if is_instance_valid(b):
			b.queue_free()
		_recall.erase(hero)


func level_up(hero) -> void:
	if game and game.get("sfx"):
		if hero == game.player:
			game.sfx.ui("levelup", -3.0)
		else:
			game.sfx.at("levelup", hero.global_position, -12.0)
	var col := Color(1.0, 0.85, 0.3)
	var r := _ground_ring(hero.global_position, 3.0, Color(col.r, col.g, col.b, 1.0), 0.15, 0.1)
	var tw := create_tween()
	tw.tween_property(r, "scale", Vector3(1.8, 1, 1.8), 0.6)
	tw.tween_callback(r.queue_free)
	_burst(hero.global_position + Vector3(0, 0.5, 0), _spark_mesh, 30, 1.0, Vector2(4, 9), 25, Color(1, 0.95, 0.6, 1), Color(1, 0.7, 0.2, 0), Vector2(0.6, 1.2), Vector3(0, -4, 0), 1.0)


func float_text(pos: Vector3, text: String, col: Color, size: int = 64) -> void:
	var l := Label3D.new()
	l.text = text
	l.modulate = col
	l.outline_modulate = Color(0, 0, 0, 0.85)
	l.outline_size = 14
	l.font_size = size
	l.pixel_size = 0.012
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.position = pos + Vector3(randf_range(-0.6, 0.6), 0, randf_range(-0.6, 0.6))
	add_child(l)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(l, "position:y", l.position.y + 2.5, 0.9).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tw.tween_property(l, "modulate:a", 0.0, 0.9).set_delay(0.35)
	tw.chain().tween_callback(l.queue_free)


var _scrap_parts: Array = []   # [[mesh, material, transform], ...]

## Chunky cog for the scrap pop: 8 square teeth, a rim, a bored hub. Axis along +Y.
func _cog_mesh(r: float, t: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var disk := CylinderMesh.new()
	disk.top_radius = r
	disk.bottom_radius = r
	disk.height = t
	disk.radial_segments = 24
	disk.rings = 1
	st.append_from(disk, 0, Transform3D.IDENTITY)
	var tooth := BoxMesh.new()
	tooth.size = Vector3(r * 0.42, t, r * 0.4)
	for i in 8:
		var a := TAU * i / 8.0
		st.append_from(tooth, 0, Transform3D(Basis(Vector3.UP, a), Vector3(sin(a), 0, cos(a)) * r * 1.12))
	st.generate_normals()
	return st.commit()


func _scrap_kit() -> Array:
	if not _scrap_parts.is_empty():
		return _scrap_parts
	# Bright, mostly self-lit brass so it reads at night and against busy ground; low metallic
	# so it doesn't mirror the dark sky and go brown.
	var brass := StandardMaterial3D.new()
	brass.no_depth_test = true   # always drawn over units and props
	brass.render_priority = 1
	brass.albedo_color = Color(0.92, 0.6, 0.18)
	brass.metallic = 0.35
	brass.roughness = 0.35
	brass.emission_enabled = true
	brass.emission = Color(0.95, 0.55, 0.12)
	brass.emission_energy_multiplier = 0.55
	brass.rim_enabled = true
	brass.rim = 0.7
	brass.rim_tint = 0.6
	var rim := StandardMaterial3D.new()
	rim.no_depth_test = true   # always drawn over units and props
	rim.render_priority = 2
	rim.albedo_color = Color(0.55, 0.33, 0.1)
	rim.metallic = 0.4
	rim.roughness = 0.45
	rim.emission_enabled = true
	rim.emission = Color(0.7, 0.38, 0.1)
	rim.emission_energy_multiplier = 0.35
	var steel := StandardMaterial3D.new()
	steel.no_depth_test = true   # always drawn over units and props
	steel.render_priority = 3
	steel.albedo_color = Color(0.85, 0.88, 0.92)
	steel.metallic = 0.3
	steel.roughness = 0.3
	steel.emission_enabled = true
	steel.emission = Color(0.75, 0.82, 0.92)
	steel.emission_energy_multiplier = 0.35
	var dark := StandardMaterial3D.new()
	dark.no_depth_test = true   # always drawn over units and props
	dark.render_priority = 4
	dark.albedo_color = Color(0.05, 0.04, 0.03)
	dark.roughness = 0.6
	var ring := TorusMesh.new()
	ring.inner_radius = 0.2
	ring.outer_radius = 0.26
	ring.rings = 24
	ring.ring_segments = 8
	var nut := CylinderMesh.new()
	nut.top_radius = 0.14
	nut.bottom_radius = 0.14
	nut.height = 0.16
	nut.radial_segments = 6
	nut.rings = 1
	var hole := CylinderMesh.new()
	hole.top_radius = 0.06
	hole.bottom_radius = 0.06
	hole.height = 0.18
	hole.radial_segments = 10
	hole.rings = 1
	var face := Basis(Vector3.RIGHT, PI * 0.5)   # axis along local Z: the cog faces the viewer
	_scrap_parts = [
		[_cog_mesh(0.34, 0.1), brass, Transform3D(face, Vector3.ZERO)],
		[ring, rim, Transform3D(face.scaled(Vector3(1, 1.6, 1)), Vector3.ZERO)],
		[nut, steel, Transform3D(face, Vector3.ZERO)],
		[hole, dark, Transform3D(face, Vector3.ZERO)],
	]
	return _scrap_parts


## Scrap reward pop: a brass cog with a steel nut springs up over the unit's head, spins like a
## coin while it rises, then shrinks away. Shown for the player's own last hits and kill credit.
func scrap_pop(pos: Vector3, amount: int, big: bool = false) -> void:
	var root := Node3D.new()
	root.position = pos
	add_child(root)
	# pop (scale) -> tilt (face the camera, which looks down ~57° from +Z) -> spin (coin flip).
	var pop := Node3D.new()
	root.add_child(pop)
	var tilt := Node3D.new()
	tilt.rotation.x = -deg_to_rad(50.0)
	pop.add_child(tilt)
	var spin := Node3D.new()
	tilt.add_child(spin)
	for part in _scrap_kit():
		var mi := MeshInstance3D.new()
		mi.mesh = part[0]
		mi.material_override = part[1]
		mi.transform = part[2]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		spin.add_child(mi)
	var l := Label3D.new()
	l.text = "+%d" % amount
	l.modulate = Color(1.0, 0.86, 0.42)
	l.outline_modulate = Color(0.05, 0.03, 0.0, 0.9)
	l.outline_size = 14
	l.font_size = 60 if big else 46
	l.pixel_size = 0.012
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.render_priority = 5
	l.position = Vector3(0, 1.0 if not big else 1.3, 0)
	root.add_child(l)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.72, 0.35)
	light.light_energy = 2.0
	light.omni_range = 4.0
	light.shadow_enabled = false
	root.add_child(light)
	var sz := 2.1 if big else 1.6
	var dur := 1.3 if big else 1.05
	pop.scale = Vector3.ONE * 0.05
	l.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(pop, "scale", Vector3.ONE * sz * 1.25, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(pop, "scale", Vector3.ONE * sz, 0.12)
	tw.tween_interval(dur - 0.5)
	tw.tween_property(pop, "scale", Vector3.ONE * 0.02, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tw.tween_callback(root.queue_free)
	var mv := create_tween()
	mv.set_parallel(true)
	mv.tween_property(root, "position:y", pos.y + (1.7 if big else 1.3), dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	# One full turn (two for big rewards), easing out so it settles face-on to the camera.
	mv.tween_property(spin, "rotation:y", TAU * (1.0 if not big else 2.0), dur).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	mv.tween_property(l, "modulate:a", 1.0, 0.12)
	mv.tween_property(l, "modulate:a", 0.0, 0.25).set_delay(dur - 0.1)
	mv.tween_property(light, "light_energy", 0.0, 0.9).set_delay(0.2)


func beam_line(from: Vector3, to: Vector3, col: Color, width: float, t: float) -> void:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = Vector3(width, width, 1.0)
	mi.mesh = b
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = col.lightened(0.5)
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = 8.0
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mi.material_override = m
	add_child(mi)
	mi.global_position = (from + to) * 0.5
	mi.look_at(to, Vector3.UP)
	mi.scale = Vector3(1, 1, from.distance_to(to))
	var tw := create_tween()
	tw.tween_property(m, "albedo_color:a", 0.0, t)
	tw.tween_callback(mi.queue_free)
	_flash_light(to, col, 3.0, 7.0, t)
