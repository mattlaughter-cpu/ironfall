extends Node3D
## Visual effects: explosions, shockwaves, muzzle flashes, slashes, telegraphs, recall beams,
## floating combat text. Everything is fire-and-forget and frees itself.

const D = preload("res://scripts/data.gd")
const FIRE_SHADER := preload("res://shaders/fire.gdshader")
const SMOKE_SHADER := preload("res://shaders/smoke.gdshader")
const RING_SHADER := preload("res://shaders/ring.gdshader")
const GEAR_SHADER := preload("res://shaders/gear_ring.gdshader")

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


## A field ticking: a quick expanding ring and a rising wisp.
func field_pulse(pos: Vector3, radius: float, col: Color) -> void:
	_ring_expand(pos, radius, Color(col.r, col.g, col.b, 0.7), 0.1, 0.05, 0.4)
	_burst(pos + Vector3(0, 0.4, 0), _spark_mesh, 8, 0.6, Vector2(1, 3), 60, col.lightened(0.3), Color(col.r, col.g, col.b, 0), Vector2(0.4, 0.8), Vector3(0, 2, 0), radius * 0.2)


## Lightning strike point: a bright flash and forked sparks.
## Healing: a rising column of green motes and a soft ring under the target.
## Gravity well: rings collapse inward toward the centre with a swirl of sparks.
func gravity_well(pos: Vector3, radius: float, col: Color, dur: float) -> void:
	for i in 3:
		var r := _gear_ring(pos, radius * (1.0 - i * 0.22), Color(col.r, col.g, col.b, 0.8), 0.1, 0.0)
		r.scale = Vector3.ONE
		var st := {"n": r}
		var tw := create_tween()
		tw.tween_interval(i * 0.12)
		tw.set_parallel(true)
		tw.tween_property(r, "scale", Vector3(0.05, 1, 0.05), dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.tween_method(func(k: float):
			var n = st.n
			if is_instance_valid(n):
				n.rotation.y = k * (3.0 if i % 2 == 0 else -3.0), 0.0, 1.0, dur)
		tw.chain().tween_callback(func():
			if is_instance_valid(st.n):
				st.n.queue_free())
	_burst(pos + Vector3(0, 0.5, 0), _spark_mesh, 20, dur, Vector2(1, 2), 180, col.lightened(0.3), Color(col.r, col.g, col.b, 0), Vector2(0.4, 0.9), Vector3(0, 1, 0), radius * 0.4)


## Turret lock: a heavy gear ring bolted to the cobbles and steam venting from the braced feet.
func turret_brace(hero, dur: float, col: Color) -> void:
	var pos: Vector3 = hero.global_position
	var r := _gear_ring(pos, 3.4, Color(col.r, col.g, col.b, 0.9), 0.26, 0.14)
	_life(r, dur)
	var r2 := _gear_ring(pos, 2.0, Color(col.r, col.g, col.b, 0.6), 0.12, 0.0)
	_life(r2, dur)
	hero.set_meta("brace_fx", [r, r2])
	_burst(pos + Vector3(0, 0.4, 0), _smoke_mesh, 14, dur, Vector2(0.5, 1.5), 40, Color(0.8, 0.8, 0.85, 0.5), Color(0.7, 0.7, 0.75, 0), Vector2(0.5, 1.0), Vector3(0, 1.5, 0), 0.4)
	_flash_light(pos + Vector3(0, 1.0, 0), col, 3.0, 6.0, minf(dur, 1.0))


## A charged electrical field: a blue shell with arcs crawling over it.
func charge_field(hero, dur: float, col: Color) -> void:
	var root := Node3D.new()
	hero.add_child(root)
	var mi := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 2.5
	sph.height = 5.0
	sph.radial_segments = 20
	mi.mesh = sph
	var m := _unshaded(col, 2.2, 0.16)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = m
	mi.position.y = 1.6
	root.add_child(mi)
	var timer := Timer.new()
	timer.wait_time = 0.14
	timer.autostart = true
	root.add_child(timer)
	timer.timeout.connect(func():
		if not is_instance_valid(hero):
			return
		var c: Vector3 = hero.global_position + Vector3(0, 1.6, 0)
		lightning(c + _on_sphere(2.3), c + _on_sphere(2.3), col, false))
	_life(root, dur)


func _on_sphere(r: float) -> Vector3:
	var v := Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1))
	if v.length() < 0.001:
		v = Vector3.UP
	return v.normalized() * r


func heal_bloom(unit, col: Color) -> void:
	var p: Vector3 = unit.global_position + Vector3(0, 0.4, 0)
	_ring_expand(p, 2.4, Color(col.r, col.g, col.b, 0.8), 0.14, 0.08, 0.5)
	_burst(p, _spark_mesh, 16, 0.8, Vector2(1, 3), 50, col.lightened(0.3), Color(col.r, col.g, col.b, 0), Vector2(0.5, 1.0), Vector3(0, 4, 0), 0.5)


func arc_burst(pos: Vector3, col: Color) -> void:
	_burst(pos, _spark_mesh, 14, 0.35, Vector2(4, 10), 180, Color(0.9, 0.95, 1, 1), Color(col.r, col.g, col.b, 0), Vector2(0.5, 1.1), Vector3.ZERO, 0.4)
	_flash_light(pos, col, 5.0, 6.0, 0.12)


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


## Chunks of road torn up by a slam: rocks and cobbles fly out and up, tumble, bounce once and settle,
## with a ring of dust. `n` chunks scatter inside `radius`.
func debris_burst(pos: Vector3, radius: float, n: int) -> void:
	var mats: Array = [Steam.metal(Color(0.62, 0.55, 0.45), 0.0, 0.9, 0.0, 0.3), Steam.metal(Color(0.42, 0.38, 0.34), 0.0, 0.9, 0.0, 0.3), Steam.metal(Color(0.7, 0.45, 0.3), 0.0, 0.9, 0.0, 0.3)]
	_burst(pos + Vector3(0, 0.3, 0), _smoke_mesh, 16, 1.2, Vector2(2.5, 6.5), 90, Color(0.5, 0.45, 0.38, 0.55), Color(0.45, 0.42, 0.38, 0), Vector2(0.8, 1.8), Vector3(0, 0.6, 0), 0.6)
	for i in n:
		var a := randf() * TAU
		var d := radius * (0.25 + 0.75 * randf())
		var land := pos + Vector3(cos(a) * d, 0.0, sin(a) * d)
		var size := randf_range(0.3, 0.75)
		var m := MeshInstance3D.new()
		var b := BoxMesh.new()
		b.size = Vector3(size * randf_range(0.8, 1.5), size * randf_range(0.6, 1.1), size * randf_range(0.8, 1.4))
		b.material = mats[i % mats.size()]
		m.mesh = b
		add_child(m)
		m.global_position = pos + Vector3(cos(a) * d * 0.15, 0.2, sin(a) * d * 0.15)
		m.rotation = Vector3(randf() * TAU, randf() * TAU, randf() * TAU)
		var peak := randf_range(2.4, 5.2)
		var spin := Vector3(randf_range(-9, 9), randf_range(-9, 9), randf_range(-9, 9))
		var start: Vector3 = m.global_position
		var st := {"n": m}
		var fly := randf_range(0.55, 0.85)
		var tw: Tween = create_tween()
		tw.tween_method(func(k: float):
			var nn = st.n
			if not is_instance_valid(nn):
				return
			var p := start.lerp(land, k)
			p.y = 0.12 + 4.0 * peak * k * (1.0 - k)
			nn.global_position = p
			nn.rotation += spin * 0.016, 0.0, 1.0, fly)
		# One small bounce, then settle and vanish.
		tw.tween_method(func(k: float):
			var nn = st.n
			if not is_instance_valid(nn):
				return
			var p: Vector3 = nn.global_position
			p.y = 0.1 + 4.0 * 0.5 * k * (1.0 - k)
			nn.global_position = p, 0.0, 1.0, 0.28)
		tw.tween_interval(randf_range(0.8, 1.6))
		tw.tween_callback(func():
			if is_instance_valid(st.n):
				st.n.queue_free())


## Ground slam: a brass gear-toothed ring that expands, a second thinner ring chasing it,
## a puff of dust and a handful of sparks kicked off the cobbles.
func shockwave(pos: Vector3, radius: float, col: Color) -> void:
	_ring_expand(pos, radius, col, 0.22, 0.12, 0.32)
	_ring_expand(pos, radius * 0.72, col.lightened(0.25), 0.12, 0.0, 0.45)
	_burst(pos + Vector3(0, 0.3, 0), _smoke_mesh, 10, 1.2, Vector2(4, 8) * sqrt(radius / 5.0), 85, Color(0.35, 0.32, 0.3, 0.6), Color(0.35, 0.32, 0.3, 0), Vector2(0.5, 1.0), Vector3(0, 0.5, 0), radius * 0.3)
	_burst(pos + Vector3(0, 0.4, 0), _spark_mesh, 12, 0.6, Vector2(3, 8), 80, Color(1, 0.85, 0.5, 1), Color(col.r, col.g, col.b, 0), Vector2(0.4, 0.8), Vector3(0, 1.5, 0))


func _ring_expand(pos: Vector3, radius: float, col: Color, thickness: float, fill: float, dur: float) -> void:
	var r := _gear_ring(pos, radius, col, thickness, fill)
	r.scale = Vector3(0.1, 1, 0.1)
	var m: ShaderMaterial = r.material_override
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(r, "scale", Vector3.ONE, dur * 0.7).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_method(func(a): m.set_shader_parameter("color", Color(col.r, col.g, col.b, a)), 1.0, 0.0, dur)
	tw.chain().tween_callback(r.queue_free)


## A flat additive ring with gear teeth, used for shockwaves and telegraphs.
func _gear_ring(pos: Vector3, radius: float, col: Color, thickness: float = 0.1, fill: float = 0.0, pulse: float = 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.orientation = PlaneMesh.FACE_Y
	q.size = Vector2(radius * 2, radius * 2)
	mi.mesh = q
	var m := ShaderMaterial.new()
	m.shader = GEAR_SHADER
	m.set_shader_parameter("color", col)
	m.set_shader_parameter("thickness", thickness)
	m.set_shader_parameter("fill", fill)
	m.set_shader_parameter("pulse", pulse)
	mi.material_override = m
	mi.position = pos + Vector3(0, 0.2, 0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


## Incoming-strike warning: a pulsing gear ring with a faint fill that ticks faster as it runs out.
func telegraph(pos: Vector3, radius: float, t: float, col: Color) -> void:
	var r := _gear_ring(pos, radius, Color(col.r, col.g, col.b, 0.85), 0.09, 0.18, 0.6)
	_life(r, t)
	var st := {"n": r}
	var tw := create_tween()
	tw.tween_method(func(k: float):
		var n = st.n
		if is_instance_valid(n):
			n.material_override.set_shader_parameter("color", Color(col.r, col.g, col.b, 0.45 + 0.5 * k)), 0.0, 1.0, t)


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


## Shield: a glass dome with a brass equator ring and two slowly counter-rotating gear rings.
func shield_bubble(hero, t: float, col: Color) -> void:
	var root := Node3D.new()
	root.position.y = 1.6
	hero.add_child(root)
	var mi := MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = 2.3
	s.height = 4.6
	s.radial_segments = 24
	mi.mesh = s
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(col.r, col.g, col.b, 0.22)
	m.rim_enabled = true
	m.rim = 0.85
	m.rim_tint = 0.9
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = 1.6
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = m
	root.add_child(mi)
	Steam.band(root, 2.35, Vector3.ZERO, Steam.brass(1.0), 0.07)
	for i in 2:
		var gr := _gear_ring(Vector3.ZERO, 2.6, Color(col.r, col.g, col.b, 0.7), 0.16, 0.0)
		gr.position.y = 0.2
		gr.rotation.x = PI * 0.5
		gr.rotation.z = i * 0.4
		gr.get_parent().remove_child(gr)
		root.add_child(gr)
		var sp := 0.8 if i == 0 else -0.5
		var st := {"n": gr}
		var tw2 := create_tween()
		tw2.set_loops()
		tw2.tween_method(func(k: float):
			var n = st.n
			if is_instance_valid(n):
				n.rotation.y = k * sp, 0.0, TAU, 2.4)
	_burst(hero.global_position + Vector3(0, 1.6, 0), _spark_mesh, 14, 0.5, Vector2(2, 5), 180, Color(1, 0.9, 0.6, 1), Color(col.r, col.g, col.b, 0), Vector2(0.4, 0.8), Vector3.ZERO, 0.4)
	var tw := create_tween()
	tw.tween_interval(maxf(0.0, t - 0.4))
	tw.tween_property(root, "scale", Vector3(1.15, 1.15, 1.15), 0.2)
	tw.tween_property(m, "albedo_color:a", 0.0, 0.2)
	tw.tween_callback(root.queue_free)


## The forcefield wall: a hex-lit pane between two emitter pylons. Frees itself after `dur`.
func force_wall(center: Vector3, along: Vector3, length: float, dur: float, col: Color) -> Node3D:
	var root := Node3D.new()
	add_child(root)
	root.global_transform = Transform3D(Basis(along, Vector3.UP, along.cross(Vector3.UP)), center)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/forcewall.gdshader")
	mat.set_shader_parameter("tint", col.lightened(0.15))
	mat.set_shader_parameter("size", Vector2(length, 3.6))
	var pane := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(length, 3.6)
	pane.mesh = quad
	pane.material_override = mat
	pane.position.y = 1.85
	pane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(pane)
	# Bright bars along the foot and crest: what reads from the top-down camera.
	for y in [0.12, 3.65]:
		Steam.box(root, Vector3(length, 0.16, 0.22), Vector3(0, y, 0), Steam.glow(col.lightened(0.2), 2.0))
	for side in [-0.5, 0.5]:
		Steam.cyl(root, 0.34, 4.0, Vector3(side * length, 2.0, 0), Steam.iron(), 10, 0.2)
		Steam.sphere(root, 0.3, Vector3(side * length, 4.15, 0), Steam.glow(col, 3.0))
	var lamp := OmniLight3D.new()
	lamp.light_color = col
	lamp.light_energy = 2.0
	lamp.omni_range = 9.0
	lamp.position.y = 2.0
	root.add_child(lamp)
	root.scale.y = 0.05
	var tw := root.create_tween()
	tw.tween_property(root, "scale:y", 1.0, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(maxf(0.0, dur - 0.48))
	tw.tween_property(root, "scale:y", 0.02, 0.3)
	tw.tween_callback(root.queue_free)
	return root


## Speed buff: a spinning gear ring under the feet and streaks trailing behind.
func haste(hero, t: float, col: Color) -> void:
	var root := Node3D.new()
	hero.add_child(root)
	var gr := _gear_ring(Vector3.ZERO, 2.2, Color(col.r, col.g, col.b, 0.8), 0.2, 0.05)
	gr.position.y = 0.15
	gr.get_parent().remove_child(gr)
	root.add_child(gr)
	var st := {"n": gr}
	var tw2 := create_tween()
	tw2.set_loops()
	tw2.tween_method(func(k: float):
		var n = st.n
		if is_instance_valid(n):
			n.rotation.y = k * TAU, 0.0, 1.0, 0.9)
	var p := GPUParticles3D.new()
	p.amount = 30
	p.lifetime = 0.35
	p.draw_pass_1 = _spark_mesh
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	m.emission_sphere_radius = 0.6
	m.direction = Vector3(0, 1, 0)
	m.spread = 20
	m.initial_velocity_min = 1.0
	m.initial_velocity_max = 3.0
	m.gravity = Vector3.ZERO
	m.scale_min = 0.4
	m.scale_max = 0.9
	var g := Gradient.new()
	g.set_color(0, col.lightened(0.4))
	g.set_color(1, Color(col.r, col.g, col.b, 0))
	var gt := GradientTexture1D.new()
	gt.gradient = g
	m.color_ramp = gt
	p.process_material = m
	p.local_coords = false
	p.position.y = 0.6
	root.add_child(p)
	_life(root, t)


## Teleport puff: a column of steam, a collapsing gear ring and a flash.
func blink(pos: Vector3, col: Color) -> void:
	_snd("steam", pos, -7.0, 1.35)
	_burst(pos + Vector3(0, 1.4, 0), _spark_mesh, 24, 0.5, Vector2(3, 8), 180, Color(1, 1, 1, 1), Color(col.r, col.g, col.b, 0), Vector2(0.8, 1.6), Vector3.ZERO, 0.8)
	_burst(pos + Vector3(0, 0.5, 0), _smoke_mesh, 10, 1.3, Vector2(1, 3), 40, Color(0.85, 0.85, 0.9, 0.6), Color(0.7, 0.7, 0.75, 0), Vector2(0.6, 1.2), Vector3(0, 3, 0), 0.5)
	var r := _gear_ring(pos, 3.0, Color(col.r, col.g, col.b, 0.9), 0.2, 0.1)
	var st := {"n": r}
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(r, "scale", Vector3(0.15, 1, 0.15), 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_method(func(k: float):
		var n = st.n
		if is_instance_valid(n):
			n.rotation.y = k * 4.0, 0.0, 1.0, 0.35)
	tw.chain().tween_callback(func():
		if is_instance_valid(st.n):
			st.n.queue_free())
	_flash_light(pos + Vector3(0, 1.5, 0), col, 5.0, 8.0, 0.25)


func make_fire_at(pos: Vector3) -> void:
	if game and game.map:
		game.map.make_fire(pos, 1.1, true)


func recall_start(hero) -> void:
	recall_cancel(hero)
	if game and game.get("sfx"):
		game.sfx.attach_loop(hero, "loop_recall", -6.0, "recall")
		game.sfx.set_loop_level(hero, 1.0, "recall")
	var col: Color = D.TEAM_COLORS[hero.team].lightened(0.25)
	var brass := Color(1.0, 0.78, 0.38)
	var root := Node3D.new()
	root.name = "RecallChannel"
	hero.add_child(root)
	# Ground gear that fills as the channel completes.
	var ring := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.orientation = PlaneMesh.FACE_Y
	q.size = Vector2(5.4, 5.4)
	ring.mesh = q
	var rm := ShaderMaterial.new()
	rm.shader = GEAR_SHADER
	rm.set_shader_parameter("color", Color(col.r, col.g, col.b, 0.95))
	rm.set_shader_parameter("thickness", 0.2)
	rm.set_shader_parameter("fill", 0.06)
	rm.set_shader_parameter("teeth", 1.0)
	ring.material_override = rm
	ring.position.y = 0.16
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(ring)
	var inner := MeshInstance3D.new()
	var q2 := QuadMesh.new()
	q2.orientation = PlaneMesh.FACE_Y
	q2.size = Vector2(2.6, 2.6)
	inner.mesh = q2
	var im := ShaderMaterial.new()
	im.shader = GEAR_SHADER
	im.set_shader_parameter("color", Color(brass.r, brass.g, brass.b, 0.7))
	im.set_shader_parameter("thickness", 0.28)
	im.set_shader_parameter("fill", 0.12)
	im.set_shader_parameter("teeth", 0.4)
	inner.material_override = im
	inner.position.y = 0.2
	inner.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(inner)
	# A tapered column, brighter as it commits, not a flat tube.
	var beam := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.28
	cyl.bottom_radius = 1.15
	cyl.height = 16.0
	cyl.radial_segments = 16
	beam.mesh = cyl
	var bm := StandardMaterial3D.new()
	bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bm.albedo_color = Color(col.r, col.g, col.b, 0.16)
	bm.emission_enabled = true
	bm.emission = col
	bm.emission_energy_multiplier = 1.4
	bm.cull_mode = BaseMaterial3D.CULL_DISABLED
	beam.material_override = bm
	beam.position.y = 8.0
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(beam)
	var bands: Array = []
	for i in 3:
		var band := MeshInstance3D.new()
		var disc := CylinderMesh.new()
		disc.top_radius = 0.85 + i * 0.28
		disc.bottom_radius = disc.top_radius
		disc.height = 0.05
		disc.radial_segments = 20
		band.mesh = disc
		var dm := StandardMaterial3D.new()
		dm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		dm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		dm.albedo_color = Color(brass.r, brass.g, brass.b, 0.55)
		dm.emission_enabled = true
		dm.emission = brass
		dm.emission_energy_multiplier = 1.6
		band.material_override = dm
		band.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(band)
		bands.append(band)
	var light := OmniLight3D.new()
	light.light_color = col
	light.light_energy = 1.6
	light.omni_range = 7.0
	light.shadow_enabled = false
	light.position.y = 2.2
	root.add_child(light)
	var tag := Label3D.new()
	tag.text = "RECALLING"
	tag.font_size = 42
	tag.pixel_size = 0.006
	tag.modulate = brass
	tag.outline_modulate = Color(0.05, 0.03, 0.02, 0.9)
	tag.outline_size = 10
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.no_depth_test = true
	tag.position = Vector3(0, 6.2, 0)
	root.add_child(tag)
	_recall[hero] = {"root": root, "ring": rm, "beam": bm, "inner": inner, "bands": bands, "light": light}


func _process(delta: float) -> void:
	var dead: Array = []
	for hero in _recall:
		if not is_instance_valid(hero) or hero.recall_t < 0.0:
			dead.append(hero)
			continue
		var ch: Dictionary = _recall[hero]
		var k := clampf(hero.recall_t / D.RECALL_TIME, 0.0, 1.0)
		ch.ring.set_shader_parameter("fill", lerpf(0.05, 0.62, k))
		var a := 0.12 + 0.22 * k + 0.05 * sin(hero.recall_t * 7.0)
		var bc: Color = ch.beam.albedo_color
		ch.beam.albedo_color = Color(bc.r, bc.g, bc.b, a)
		ch.light.light_energy = 1.2 + 2.2 * k
		ch.inner.rotation.y -= delta * 0.8
		var bands: Array = ch.bands
		for i in bands.size():
			var band: MeshInstance3D = bands[i]
			var u := fposmod(hero.recall_t * 0.55 + float(i) / 3.0, 1.0)
			band.position.y = 0.4 + u * 7.5
			band.rotation.y += delta * (1.4 if i % 2 == 0 else -1.1)
			var dm := band.material_override as StandardMaterial3D
			var c: Color = dm.albedo_color
			dm.albedo_color = Color(c.r, c.g, c.b, lerpf(0.7, 0.05, u))
	for hero in dead:
		recall_cancel(hero)


func recall_cancel(hero) -> void:
	if game and game.get("sfx"):
		game.sfx.detach_loop(hero, "recall")
	if _recall.has(hero):
		var ch = _recall[hero]
		var node = ch.root if ch is Dictionary else ch
		if is_instance_valid(node):
			node.queue_free()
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



## A jagged lightning bolt: a wide blue glow with a thin white core, kinked along its length, gone in a flash.
func lightning(from: Vector3, to: Vector3, col: Color, snd: bool = true) -> void:
	if snd:
		_snd("zap", (from + to) * 0.5, -6.0, randf_range(0.85, 1.25))
	var glow := Color(0.25, 0.5, 1.0)
	var hot := Color(0.9, 0.96, 1.0)
	var axis := to - from
	var side := axis.cross(Vector3.UP)
	side = side.normalized() if side.length() > 0.001 else Vector3.RIGHT
	var up := side.cross(axis.normalized() if axis.length() > 0.001 else Vector3.FORWARD).normalized()
	for bolt in 2:
		var pts: Array = [from]
		var n := 5
		for i in n - 1:
			var t := float(i + 1) / float(n)
			var wob := sin(t * PI)
			var p: Vector3 = from.lerp(to, t)
			p += side * randf_range(-1.5, 1.5) * wob
			p += up * randf_range(-1.1, 1.1) * wob
			pts.append(p)
		pts.append(to)
		for i in pts.size() - 1:
			_bolt_seg(pts[i], pts[i + 1], glow, 0.2 if bolt == 0 else 0.1, 0.28)
			_bolt_seg(pts[i], pts[i + 1], hot, 0.06, 0.32)
		# A short fork off the middle of the bolt.
		if bolt == 0 and pts.size() > 3:
			var mid: Vector3 = pts[2]
			var fork := mid + side * randf_range(1.5, 3.0) + up * randf_range(-1.0, 1.0)
			_bolt_seg(mid, fork, glow, 0.3, 0.24)
			_bolt_seg(mid, fork, hot, 0.08, 0.28)
	arc_burst(to, hot)
	_flash_light(to, hot, 9.0, 10.0, 0.1)
	_flash_light(from, glow, 5.0, 6.0, 0.08)


func _bolt_seg(a: Vector3, b: Vector3, col: Color, width: float, life: float) -> void:
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(width, width, 1.0)
	mi.mesh = box
	var m := _unshaded(col, 3.5, 1.0)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	mi.global_position = (a + b) * 0.5
	var d := b - a
	if d.length() > 0.02:
		mi.look_at(b, Vector3.UP)
	mi.scale = Vector3(1, 1, maxf(d.length(), 0.02))
	var tw := create_tween()
	tw.tween_property(m, "albedo_color:a", 0.0, life)
	tw.tween_callback(mi.queue_free)


## A plain expanding ring, no gear teeth, for the EMP shock.
func _elec_ring(pos: Vector3, radius: float, col: Color, dur: float) -> void:
	var r := _ground_ring(pos, radius, Color(col.r, col.g, col.b, 1.0), 0.035, 0.2)
	r.scale = Vector3(0.05, 1, 0.05)
	var m: ShaderMaterial = r.material_override
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(r, "scale", Vector3.ONE, dur * 0.55).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_method(func(a): m.set_shader_parameter("color", Color(col.r, col.g, col.b, a)), 1.0, 0.0, dur)
	tw.chain().tween_callback(r.queue_free)


## EMP: a white-blue flash that blows outward, an electric ring, and bolts licking out to the edge.
func emp_pulse(pos: Vector3, radius: float, col: Color) -> void:
	_snd("tesla", pos, -1.0, 0.65)
	_snd("zap", pos, -3.0, 0.55)
	var flash := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 0.5
	sph.height = 1.0
	sph.radial_segments = 16
	flash.mesh = sph
	var m := _unshaded(Color(0.6, 0.8, 1.0), 4.0, 0.6)
	flash.material_override = m
	flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(flash)
	flash.global_position = pos + Vector3(0, 1.5, 0)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(flash, "scale", Vector3.ONE * radius * 0.4, 0.8).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(m, "albedo_color:a", 0.0, 0.4)
	tw.chain().tween_callback(flash.queue_free)
	_elec_ring(pos, radius, Color(0.55, 0.9, 1.0), 0.5)
	_elec_ring(pos, radius * 0.6, Color(1.0, 1.0, 1.0), 0.35)
	var origin := pos + Vector3(0, 2.0, 0)
	for i in 8:
		var a := TAU * float(i) / 10.0 + randf_range(-0.15, 0.15)
		var end := pos + Vector3(cos(a), 0.2, sin(a)) * radius * randf_range(0.7, 1.05)
		lightning(origin, end, Color(0.55, 0.82, 1.0), false)
	_burst(pos + Vector3(0, 1.2, 0), _spark_mesh, 30, 0.5, Vector2(6, 16), 180, Color(0.8, 0.92, 1, 1), Color(0.3, 0.5, 1, 0), Vector2(0.4, 0.9), Vector3.ZERO, 0.6)
	_flash_light(pos + Vector3(0, 2, 0), Color(0.7, 0.9, 1.0), 18.0, radius * 3.0, 0.28)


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
	var d := to - from
	if d.length() > 0.05:
		mi.look_at(to, Vector3.UP)
	mi.scale = Vector3(1, 1, maxf(d.length(), 0.05))
	var tw := create_tween()
	tw.tween_property(m, "albedo_color:a", 0.0, t)
	tw.tween_callback(mi.queue_free)
	_flash_light(to, col, 3.0, 7.0, t)


# =============================================================================================
# RATTLER, TINKER, CHRONO
# =============================================================================================

const Steam = preload("res://scripts/steam.gd")
const Vic = preload("res://scripts/victorian.gd")

var _casing_mesh: CylinderMesh
var _bomb_mat: StandardMaterial3D


## Self-lit glow material. Lit (not unshaded) so the emission can go past white and bloom.
func _unshaded(col: Color, energy: float = 2.0, alpha: float = 1.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(col.r * 0.3, col.g * 0.3, col.b * 0.3, alpha)
	m.roughness = 1.0
	m.disable_receive_shadows = true
	if alpha < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = energy
	return m


## Blink a light / glow node on and off for as long as it lives (tween bound to the node).
func _blinker(n: Node3D, period: float, speed_up: float = 0.0) -> void:
	var tw := n.create_tween().set_loops()
	tw.tween_property(n, "visible", false, period * 0.5)
	tw.tween_property(n, "visible", true, period * 0.5)
	if speed_up > 0.0:
		# The fuse blinks faster and faster.
		n.create_tween().tween_method(func(v: float): tw.set_speed_scale(v), 1.0, 1.0 + speed_up, maxf(0.1, period * 4.0))


# --- Rattler -------------------------------------------------------------------------------------

## Barrels whine up to speed, blaze for `dur`, then spin down venting steam.
func gatling_spinup(hero, spin: float, dur: float) -> void:
	_snd("minigun_spin", hero.global_position, -2.0, 1.0)
	if game and game.get("sfx"):
		game.sfx.attach_loop(hero, "minigun_fire", -4.0, "gat")
		game.sfx.set_loop_level(hero, 0.15, "gat")
	var tw := create_tween()
	tw.tween_method(func(v: float):
		if is_instance_valid(hero):
			hero.set_meta("spin_boost", v)
			if game and game.get("sfx"):
				game.sfx.set_loop_level(hero, 0.2 + 0.8 * ((v - 1.0) / 8.0), "gat")
		, 1.0, 9.0, spin).set_ease(Tween.EASE_IN)
	tw.tween_interval(dur)
	tw.tween_callback(func():
		if is_instance_valid(hero):
			if game and game.get("sfx"):
				game.sfx.detach_loop(hero, "gat")
			_snd("minigun_down", hero.global_position, -4.0, 1.0)
			var tip: Vector3 = hero.global_position + Vector3(sin(hero.facing), 0, cos(hero.facing)) * 2.2 + Vector3(0, 1.6, 0)
			_burst(tip, _smoke_mesh, 8, 1.4, Vector2(0.5, 1.6), 40, Color(0.9, 0.9, 0.9, 0.45), Color(0.8, 0.8, 0.8, 0), Vector2(0.3, 0.6), Vector3(0, 1.5, 0), 0.3))
	tw.tween_method(func(v: float):
		if is_instance_valid(hero):
			hero.set_meta("spin_boost", v), 9.0, 1.0, 0.8).set_ease(Tween.EASE_OUT)


## One gunship round: a hot tracer streaking from the gondola to a ground point and a small splash.
var _strafe_mesh: BoxMesh

func strafe_round(from: Vector3, to: Vector3) -> void:
	if _strafe_mesh == null:
		_strafe_mesh = BoxMesh.new()
		_strafe_mesh.size = Vector3(0.17, 0.17, 4.2)
		_strafe_mesh.material = _unshaded(Color(1.0, 0.8, 0.45), 12.0)
	var st := MeshInstance3D.new()
	st.mesh = _strafe_mesh
	st.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(st)
	var d := (to - from).normalized()
	var mf := MeshInstance3D.new()
	var mq := SphereMesh.new()
	mq.radius = 0.3
	mq.height = 0.6
	mq.radial_segments = 8
	mq.rings = 4
	mq.material = _unshaded(Color(1.0, 0.8, 0.4), 9.0, 0.95)
	mf.mesh = mq
	mf.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mf)
	mf.global_position = from + d * 0.5
	get_tree().create_timer(0.05).timeout.connect(mf.queue_free)
	st.global_position = from + d * 1.6
	st.look_at(st.global_position + d, Vector3.UP if absf(d.y) < 0.95 else Vector3.RIGHT)
	var tw := st.create_tween()
	tw.tween_property(st, "global_position", to - d * 0.4, 0.1)
	tw.tween_callback(func():
		var g := Vector3(to.x, 0.2, to.z)
		_burst(g, _spark_mesh, 4, 0.3, Vector2(3, 7), 55, Color(1, 0.85, 0.5, 1), Color(1, 0.4, 0.1, 0), Vector2(0.3, 0.7), Vector3(0, -14, 0))
		_burst(g, _smoke_mesh, 1, 0.7, Vector2(0.4, 1.2), 40, Color(0.5, 0.45, 0.4, 0.45), Color(0.4, 0.38, 0.35, 0), Vector2(0.3, 0.6), Vector3(0, 0.5, 0), 0.2)
		st.queue_free())


## One round of the gatling stream: a white-hot streak racing down the line and a star-shaped
## muzzle flash that strobes with every shot.
var _streak_mesh: BoxMesh
var _flash_mesh: QuadMesh

func gatling_streak(from: Vector3, dir: Vector3, rng: float, i: int) -> void:
	if _streak_mesh == null:
		_streak_mesh = BoxMesh.new()
		_streak_mesh.size = Vector3(0.16, 0.16, 5.5)
		_streak_mesh.material = _unshaded(Color(1.0, 0.78, 0.4), 12.0)
		_flash_mesh = QuadMesh.new()
		_flash_mesh.size = Vector2(2.6, 2.6)
		var fm := _unshaded(Color(1.0, 0.8, 0.4), 6.0, 0.9)
		fm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		fm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_flash_mesh.material = fm
	for k in 2:
		var d := dir.rotated(Vector3.UP, (0.035 if k == 0 else -0.03) * (1.0 + float(i % 3)))
		var st := MeshInstance3D.new()
		st.mesh = _streak_mesh
		st.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(st)
		st.global_position = from + d * (2.0 + k * 1.5)
		st.look_at(st.global_position + d, Vector3.UP)
		var held := {"n": st, "far": from + d * maxf(4.0, rng - 2.0 - k * 2.0)}
		var tw := st.create_tween()
		tw.tween_property(st, "global_position", held.far, rng / 120.0)
		tw.tween_callback(func():
			var far: Vector3 = held.far
			var n: Node3D = held.n
			var g := Vector3(far.x, 0.2, far.z)
			_burst(g, _spark_mesh, 5, 0.3, Vector2(3, 7), 50, Color(1, 0.85, 0.5, 1), Color(1, 0.4, 0.1, 0), Vector2(0.4, 0.8), Vector3(0, -14, 0))
			_burst(g, _smoke_mesh, 2, 0.8, Vector2(0.5, 1.5), 40, Color(0.45, 0.4, 0.35, 0.5), Color(0.4, 0.38, 0.35, 0), Vector2(0.3, 0.6), Vector3(0, 0.5, 0), 0.2)
			if is_instance_valid(n):
				n.queue_free())
	if i % 3 == 0:
		_flash_light(from, Color(1.0, 0.7, 0.35), 5.0, 9.0, 0.08)
	var fl := MeshInstance3D.new()
	fl.mesh = _flash_mesh
	fl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(fl)
	fl.global_position = from + dir * 0.3
	fl.rotation.z = float(i) * 0.9
	fl.scale = Vector3.ONE * (0.8 + 0.5 * float(i % 3) / 2.0)
	var tw2 := fl.create_tween()
	tw2.tween_property(fl, "scale", Vector3.ONE * 0.2, 0.06)
	tw2.tween_callback(fl.queue_free)


## A brass shell casing flicked out of the breech.
func shell_casing(hero, dir: Vector3) -> void:
	if _casing_mesh == null:
		_casing_mesh = CylinderMesh.new()
		_casing_mesh.top_radius = 0.045
		_casing_mesh.bottom_radius = 0.045
		_casing_mesh.height = 0.16
		_casing_mesh.radial_segments = 6
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true
		m.metallic = 0.9
		m.roughness = 0.3
		m.emission_enabled = true
		m.emission = Color(0.5, 0.3, 0.05)
		_casing_mesh.material = m
	var side := dir.cross(Vector3.UP).normalized()
	var pos: Vector3 = hero.global_position + Vector3(0, 1.4, 0) + side * 0.9 + dir * 0.4
	var p := _burst(pos, _casing_mesh, 2, 0.9, Vector2(3.5, 6.0), 30, Color(1.0, 0.78, 0.35, 1), Color(0.8, 0.55, 0.2, 1), Vector2(1, 1), Vector3(0, -22, 0), 0.05)
	(p.process_material as ParticleProcessMaterial).direction = (Vector3.UP * 1.2 + side).normalized()
	(p.process_material as ParticleProcessMaterial).angular_velocity_min = -900
	(p.process_material as ParticleProcessMaterial).angular_velocity_max = 900


## The cluster canister: a finned brass bomb with a blinking red fuse lamp.
func make_canister(col: Color) -> Node3D:
	var n := Node3D.new()
	add_child(n)
	var brass := Steam.brass(1.0)
	var iron := Steam.iron(1.0)
	Steam.cyl(n, 0.3, 0.8, Vector3.ZERO, brass, 12)
	Steam.cyl(n, 0.3, 0.32, Vector3(0, 0.56, 0), iron, 12, 0.05)
	Steam.cyl(n, 0.32, 0.08, Vector3(0, 0.18, 0), iron, 12)
	Steam.cyl(n, 0.32, 0.08, Vector3(0, -0.2, 0), Steam.metal(col.darkened(0.2), 0.0, 0.3, 0.0, 0.4), 12)
	for k in 4:
		var f := Steam.box(n, Vector3(0.04, 0.36, 0.34), Vector3(0, -0.5, 0), iron)
		f.rotation.y = PI * 0.5 * k
		f.position = Vector3(cos(PI * 0.5 * k) * 0.22, -0.5, sin(PI * 0.5 * k) * 0.22)
	var lamp := Steam.sphere(n, 0.09, Vector3(0, 0.78, 0), _unshaded(Color(1.0, 0.15, 0.1), 6.0))
	_blinker(lamp, 0.16)
	var tr := _burst(Vector3.ZERO, _smoke_mesh, 14, 0.6, Vector2(0.1, 0.4), 20, Color(0.8, 0.78, 0.75, 0.35), Color(0.6, 0.6, 0.6, 0), Vector2(0.15, 0.35), Vector3.ZERO, 0.1)
	tr.one_shot = false
	tr.explosiveness = 0.0
	tr.local_coords = false
	remove_child(tr)
	n.add_child(tr)
	tr.position = Vector3(0, -0.6, 0)
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	return n


## The airburst over the target: a sharp flash, a puff and a crack.
func cluster_pop(pos: Vector3) -> void:
	_snd("explode", pos, -5.0, 1.45)
	_snd("cannon", pos, -9.0, 1.9)
	_burst(pos, _spark_mesh, 26, 0.5, Vector2(6, 14), 180, Color(1, 0.95, 0.7, 1), Color(1, 0.35, 0.1, 0), Vector2(0.6, 1.2), Vector3(0, -12, 0), 0.3)
	_burst(pos, _smoke_mesh, 6, 1.4, Vector2(1, 3), 180, Color(0.3, 0.28, 0.26, 0.6), Color(0.4, 0.38, 0.36, 0), Vector2(0.4, 0.9), Vector3(0, 0.6, 0), 0.4)
	_flash_light(pos, Color(1.0, 0.7, 0.35), 6.0, 12.0, 0.2)


## One bomblet: flies from the airburst to `land`, bounces once and sits blinking (faster and
## faster) until it goes off at `fuse`.
func bomblet(from: Vector3, land: Vector3, fly: float, hop: float, fuse: float) -> void:
	if _bomb_mat == null:
		_bomb_mat = StandardMaterial3D.new()
		_bomb_mat.albedo_color = Color(0.08, 0.075, 0.07)
		_bomb_mat.metallic = 0.7
		_bomb_mat.roughness = 0.45
	var n := Node3D.new()
	add_child(n)
	var body := Steam.sphere(n, 0.2, Vector3.ZERO, _bomb_mat)
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	Steam.cyl(n, 0.07, 0.12, Vector3(0, 0.22, 0), Steam.brass(), 6)
	var lamp := Steam.sphere(n, 0.08, Vector3(0, 0.3, 0), _unshaded(Color(1.0, 0.12, 0.08), 8.0))
	lamp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_blinker(lamp, 0.18, 3.0)
	var trail := _burst(Vector3.ZERO, _spark_mesh, 10, 0.25, Vector2(0.2, 0.8), 30, Color(1, 0.6, 0.2, 1), Color(1, 0.3, 0.1, 0), Vector2(0.3, 0.6), Vector3.ZERO, 0.05)
	trail.one_shot = false
	trail.explosiveness = 0.0
	trail.local_coords = false
	remove_child(trail)
	n.add_child(trail)
	n.global_position = from
	var ground := land + Vector3(0, 0.2, 0)
	var tw := n.create_tween()
	tw.tween_method(func(t: float):
		var p := from.lerp(ground, t)
		p.y += 1.4 * 4.0 * t * (1.0 - t)
		n.global_position = p
		n.rotation.z += 0.4, 0.0, 1.0, fly)
	tw.tween_callback(func(): trail.emitting = false)
	tw.tween_property(n, "global_position", ground + Vector3(0, 0.55, 0), hop * 0.5).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tw.tween_property(n, "global_position", ground, hop * 0.5).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tw.tween_interval(maxf(0.0, fuse - fly - hop))
	tw.tween_callback(n.queue_free)


func mini_blast(pos: Vector3, blast: float) -> void:
	explosion(pos + Vector3(0, 0.3, 0), 1.0, Color(1.0, 0.5, 0.2))
	shockwave(pos, blast, Color(1.0, 0.45, 0.15))


## Bombing zeppelin (nose at -Z): a riveted canvas envelope with brass hoops and a team stripe,
## an iron gondola with lit windows, tail fins, twin pusher propellers and a red bomb-bay lamp.
func make_zeppelin(col: Color) -> Node3D:
	var root := Node3D.new()
	add_child(root)
	var canvas := StandardMaterial3D.new()
	canvas.albedo_color = Color(0.72, 0.66, 0.55)
	canvas.roughness = 0.85
	var brass := Steam.brass(1.0)
	var iron := Steam.iron(1.0)
	var env := Steam.sphere(root, 1.0, Vector3.ZERO, canvas)
	env.scale = Vector3(2.4, 2.4, 7.0)
	for z in [-4.2, -1.5, 1.5, 4.2]:
		var rr := 2.4 * sqrt(maxf(0.05, 1.0 - (z / 7.0) * (z / 7.0)))
		var hoop := Steam.cyl(root, rr + 0.04, 0.18, Vector3(0, 0, z), brass, 24)
		hoop.rotation.x = PI * 0.5
	var stripe := Steam.cyl(root, 2.42, 1.4, Vector3(0, 0, 0), Steam.metal(col.darkened(0.15), 0.0, 0.3, 0.0, 0.45), 24)
	stripe.rotation.x = PI * 0.5
	stripe.scale = Vector3(1, 1, 1)
	for k in 4:
		var fin := Steam.box(root, Vector3(0.12, 2.2, 2.4), Vector3.ZERO, Steam.metal(col.darkened(0.3), 0.0, 0.4, 0.0, 0.5))
		fin.rotation.z = PI * 0.5 * k
		fin.position = Vector3(cos(PI * 0.5 * k + PI * 0.5) * 1.6, sin(PI * 0.5 * k + PI * 0.5) * 1.6, 6.0)
		fin.rotation = Vector3(0, 0, PI * 0.5 * k)
	var gond := Steam.box(root, Vector3(1.3, 1.0, 4.2), Vector3(0, -3.0, 0.4), iron)
	for z2 in [-1.2, -0.4, 0.4, 1.2]:
		for sx in [-1, 1]:
			Steam.box(root, Vector3(0.05, 0.32, 0.45), Vector3(0.66 * sx, -2.9, z2 + 0.4), _unshaded(Color(1.0, 0.72, 0.35), 3.0))
	for z3 in [-1.2, 1.6]:
		Steam.box(root, Vector3(0.12, 0.9, 0.12), Vector3(0.5, -2.15, z3), iron)
		Steam.box(root, Vector3(0.12, 0.9, 0.12), Vector3(-0.5, -2.15, z3), iron)
	# Three gatling guns slung under the gondola, barrels spinning.
	for gi in 3:
		var gun := Node3D.new()
		gun.position = Vector3((float(gi) - 1.0) * 2.4, -3.45 if gi != 1 else -3.95, -0.3)
		root.add_child(gun)
		if gi != 1:
			# Outrigger sponson carrying the outer guns clear of the hull.
			Steam.box(root, Vector3(2.3, 0.14, 0.35), Vector3((float(gi) - 1.0) * 1.25, -3.0, -0.3), iron)
			Steam.box(root, Vector3(0.12, 0.7, 0.35), Vector3((float(gi) - 1.0) * 2.4, -3.0, -0.3), iron)
		Steam.box(gun, Vector3(0.34, 0.5, 0.34), Vector3(0, 0.38, 0), iron)
		Steam.cyl(gun, 0.2, 0.18, Vector3(0, 0.1, 0), brass, 12)
		var bar := Node3D.new()
		bar.position = Vector3(0, -0.2, 0)
		gun.add_child(bar)
		for bi in 6:
			var ba := TAU * float(bi) / 6.0
			Steam.cyl(bar, 0.045, 0.95, Vector3(cos(ba) * 0.12, -0.35, sin(ba) * 0.12), iron, 6)
		Steam.cyl(bar, 0.2, 0.05, Vector3(0, -0.7, 0), brass, 12)
		var spin := bar.create_tween().set_loops()
		spin.tween_property(bar, "rotation:y", TAU, 0.22).as_relative()
	var lamp := Steam.sphere(root, 0.22, Vector3(0, -3.55, 0.6), _unshaded(Color(1.0, 0.15, 0.1), 8.0))
	_blinker(lamp, 0.4)
	for sx2 in [-1.0, 1.0]:
		var hub := Node3D.new()
		hub.position = Vector3(1.4 * sx2, -2.6, 2.8)
		root.add_child(hub)
		Steam.cyl(hub, 0.25, 0.7, Vector3(0, 0, 0), brass, 10).rotation.x = PI * 0.5
		var prop := Node3D.new()
		prop.position = Vector3(0, 0, 0.45)
		hub.add_child(prop)
		for b in 3:
			var bl := Steam.box(prop, Vector3(0.18, 1.5, 0.06), Vector3.ZERO, iron)
			bl.rotation.z = TAU * b / 3.0
		var pt := prop.create_tween().set_loops()
		pt.tween_property(prop, "rotation:z", TAU, 0.18).as_relative()
		var sm := Steam.steam(hub, Vector3(0, 0.3, 0.2), 0.6, 0.25)
		sm.local_coords = false
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.6, 0.35)
	l.light_energy = 2.0
	l.omni_range = 10.0
	l.position = Vector3(0, -3.6, 0.5)
	root.add_child(l)
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	root.scale = Vector3.ONE * 1.15
	return root


# --- Tinker ---------------------------------------------------------------------------------------

## A turret: meta "head" (yaws toward the target) and "muzzle" (shot origin).
func make_turret(big: bool, col: Color) -> Node3D:
	var root := Node3D.new()
	add_child(root)
	var brass := Steam.brass(1.0)
	var iron := Steam.iron(1.0)
	var copper := Steam.copper()
	var team := Steam.metal(col.darkened(0.2), 0.0, 0.3, 0.0, 0.45)
	var head := Node3D.new()
	root.add_child(head)
	var muzzle := Node3D.new()
	head.add_child(muzzle)
	if not big:
		for k in 3:
			var a := TAU * k / 3.0
			var leg := Steam.box(root, Vector3(0.12, 1.3, 0.12), Vector3(cos(a) * 0.45, 0.55, sin(a) * 0.45), iron)
			leg.rotation = Vector3(sin(a) * 0.45, 0, -cos(a) * 0.45)
		Steam.cyl(root, 0.42, 0.25, Vector3(0, 1.15, 0), brass, 14)
		head.position = Vector3(0, 1.45, 0)
		Steam.box(head, Vector3(0.6, 0.45, 0.8), Vector3(0, 0.05, 0), iron)
		Steam.box(head, Vector3(0.62, 0.12, 0.82), Vector3(0, 0.3, 0), team)
		var bar := Steam.cyl(head, 0.09, 1.2, Vector3(0, 0.08, 0.85), Steam.steel_mat(), 10)
		bar.rotation.x = PI * 0.5
		var ring := Steam.cyl(head, 0.13, 0.14, Vector3(0, 0.08, 1.42), brass, 10)
		ring.rotation.x = PI * 0.5
		var tank := Steam.cyl(head, 0.22, 0.6, Vector3(0, 0.05, -0.55), copper, 12)
		tank.rotation.x = PI * 0.5
		var lamp := Steam.sphere(head, 0.08, Vector3(0, 0.42, -0.2), _unshaded(col, 5.0))
		_blinker(lamp, 0.8)
		muzzle.position = Vector3(0, 0.08, 1.55)
		Steam.steam(head, Vector3(0, 0.4, -0.75), 0.35, 0.15)
	else:
		# Big Bertha: a siege mortar on a two-wheeled carriage with its own little boiler.
		Steam.box(root, Vector3(1.6, 0.35, 2.6), Vector3(0, 0.5, 0), iron)
		for sx in [-1.0, 1.0]:
			var wh := Vic.spoked_wheel(root, Vector3(0.95 * sx, 0.85, -0.3), 0.85, Steam.metal(Color(0.25, 0.14, 0.07), 0.0, 0.5, 0.0, 0.7), 10)
			wh.rotation.y = 0.0
		head.position = Vector3(0, 1.0, 0)
		Steam.box(head, Vector3(1.0, 0.7, 1.2), Vector3(0, 0.3, -0.2), iron)
		var pitch := Node3D.new()
		pitch.position = Vector3(0, 0.7, 0)
		pitch.rotation.x = -0.6
		head.add_child(pitch)
		var barrel := Steam.cyl(pitch, 0.42, 3.0, Vector3(0, 0, 1.2), Steam.metal(Color(0.12, 0.11, 0.1), 0.0, 0.6, 1.0, 0.55), 18, 0.36)
		barrel.rotation.x = PI * 0.5
		for z in [0.2, 1.0, 1.9]:
			var bnd := Steam.cyl(pitch, 0.46, 0.14, Vector3(0, 0, z), brass, 18)
			bnd.rotation.x = PI * 0.5
		var mz := Steam.cyl(pitch, 0.5, 0.3, Vector3(0, 0, 2.7), brass, 18)
		mz.rotation.x = PI * 0.5
		var br := Steam.sphere(pitch, 0.55, Vector3(0, 0, -0.35), iron)
		br.scale = Vector3(1, 1, 0.8)
		var boiler := Steam.cyl(root, 0.4, 1.0, Vector3(0, 1.0, -1.25), copper, 14)
		Steam.chimney(root, Vector3(0, 1.5, -1.25), 1.0, 0.14, 0.8)
		var pen := Steam.box(root, Vector3(0.04, 0.6, 0.9), Vector3(0.7, 2.5, -1.25), team)
		pen.rotation.y = 0.2
		Steam.cyl(root, 0.03, 2.2, Vector3(0.7, 1.6, -1.6), iron, 6)
		muzzle.position = Vector3(0, 0.7, 0) + Basis(Vector3.RIGHT, -0.6) * Vector3(0, 0, 2.9)
		var lamp2 := Steam.sphere(head, 0.1, Vector3(0.45, 0.75, -0.6), _unshaded(col, 5.0))
		_blinker(lamp2, 1.0)
	root.set_meta("head", head)
	root.set_meta("muzzle", muzzle)
	root.scale = Vector3.ONE * (1.25 if big else 1.45)
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	return root


func turret_drop(t: Node3D, big: bool) -> void:
	var to := t.global_position
	t.global_position = to + Vector3(0, 9.0, 0)
	var tw := t.create_tween()
	tw.tween_property(t, "global_position", to, 0.28).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tw.tween_callback(func():
		_snd("metal", to, -2.0 if big else -6.0, 0.6 if big else 0.9)
		_snd("latch", to, -4.0, 0.8)
		_burst(to + Vector3(0, 0.3, 0), _smoke_mesh, 12 if big else 7, 1.2, Vector2(2, 5), 85, Color(0.45, 0.4, 0.35, 0.6), Color(0.4, 0.38, 0.35, 0), Vector2(0.5, 1.1), Vector3(0, 0.4, 0), 0.6)
		shockwave(to, 3.5 if big else 2.0, Color(1.0, 0.75, 0.35)))


func turret_shot(from: Vector3, to: Vector3, col: Color) -> void:
	beam_line(from, to, Color(1.0, 0.75, 0.35), 0.07, 0.07)
	_burst(from, _spark_mesh, 5, 0.18, Vector2(3, 6), 30, Color(1, 1, 0.8, 1), Color(col.r, col.g, col.b, 0), Vector2(0.6, 1.0), Vector3.ZERO)
	_burst(to, _spark_mesh, 6, 0.3, Vector2(3, 7), 120, Color(1, 0.9, 0.6, 1), Color(1, 0.4, 0.1, 0), Vector2(0.4, 0.8), Vector3(0, -10, 0))


## A heavy shell lobbed high from Big Bertha, trailing smoke.
func mortar_shell(from: Vector3, to: Vector3, fly: float) -> void:
	var n := Node3D.new()
	add_child(n)
	Steam.sphere(n, 0.28, Vector3.ZERO, Steam.iron())
	var tr := _burst(Vector3.ZERO, _smoke_mesh, 20, 0.8, Vector2(0.1, 0.4), 20, Color(0.7, 0.68, 0.65, 0.5), Color(0.6, 0.6, 0.6, 0), Vector2(0.2, 0.5), Vector3.ZERO, 0.1)
	tr.one_shot = false
	tr.explosiveness = 0.0
	tr.local_coords = false
	remove_child(tr)
	n.add_child(tr)
	n.global_position = from
	var h := 5.0 + from.distance_to(to) * 0.25
	var tw := n.create_tween()
	tw.tween_method(func(t: float):
		var p := from.lerp(to, t)
		p.y += 4.0 * h * t * (1.0 - t)
		n.global_position = p, 0.0, 1.0, fly)
	tw.tween_callback(n.queue_free)


func turret_expire(t: Node3D) -> void:
	if not is_instance_valid(t):
		return
	var p := t.global_position
	_snd("steam", p, -6.0, 0.9)
	explosion(p + Vector3(0, 0.8, 0), 0.9, Color(1.0, 0.6, 0.3))
	_burst(p + Vector3(0, 1.0, 0), _smoke_mesh, 8, 1.6, Vector2(1, 3), 60, Color(0.85, 0.85, 0.85, 0.5), Color(0.8, 0.8, 0.8, 0), Vector2(0.5, 1.0), Vector3(0, 1.5, 0), 0.4)
	t.queue_free()


# --- Chrono ---------------------------------------------------------------------------------------

## The balance wheel: a whirling brass escapement wheel with a glowing rim.
func make_balance_wheel(pos: Vector3, col: Color) -> Node3D:
	var n := Node3D.new()
	add_child(n)
	n.global_position = pos
	n.scale = Vector3.ONE * 1.35
	var spin := Node3D.new()
	n.add_child(spin)
	var g := MeshInstance3D.new()
	g.mesh = Steam.gear_mesh(1.0, 0.16, 16)
	g.material_override = Steam.brass(1.0)
	spin.add_child(g)
	var rim := MeshInstance3D.new()
	var tor := TorusMesh.new()
	tor.inner_radius = 1.12
	tor.outer_radius = 1.22
	tor.rings = 32
	rim.mesh = tor
	rim.material_override = _unshaded(Color(1.0, 0.8, 0.35).lerp(col, 0.25), 4.0)
	spin.add_child(rim)
	var hub := Steam.sphere(spin, 0.2, Vector3.ZERO, _unshaded(col, 5.0))
	hub.scale = Vector3(1, 0.6, 1)
	var tw := spin.create_tween().set_loops()
	tw.tween_property(spin, "rotation:y", TAU, 0.22).as_relative()
	var tr := _burst(Vector3.ZERO, _spark_mesh, 24, 0.35, Vector2(0.5, 2.0), 180, Color(1, 0.85, 0.5, 1), Color(1, 0.6, 0.2, 0), Vector2(0.4, 0.8), Vector3.ZERO, 1.0)
	tr.one_shot = false
	tr.explosiveness = 0.0
	tr.local_coords = false
	remove_child(tr)
	n.add_child(tr)
	_snd("blade", pos, -2.0, 0.6)
	_snd("field", pos, -8.0, 1.6)
	return n


## Rewind: golden afterimages along the path walked back, and a ring at each end.
func rewind_trail(hero, hist: Array, pick: Dictionary, col: Color) -> void:
	var gold := Color(1.0, 0.8, 0.35)
	var from: Vector3 = hero.global_position
	var to: Vector3 = pick.pos
	_snd("glitch", from, -2.0, 0.75)
	_snd("charge", to, -6.0, 0.45)
	_snd("bell", to, -6.0, 1.3)
	var start := hist.find(pick)
	var pts: Array = []
	for i in range(maxi(start, 0), hist.size(), 2):
		pts.append(hist[i].pos)
	pts.append(from)
	for i in pts.size():
		var p: Vector3 = pts[i]
		var ghost := MeshInstance3D.new()
		var cap := CapsuleMesh.new()
		cap.radius = 0.7
		cap.height = 2.8
		ghost.mesh = cap
		var m := _unshaded(gold, 2.5, 0.35)
		ghost.material_override = m
		ghost.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(ghost)
		ghost.global_position = p + Vector3(0, 1.4, 0)
		var tw := ghost.create_tween()
		tw.tween_interval(0.04 * float(pts.size() - i))
		tw.tween_property(m, "albedo_color:a", 0.0, 0.5)
		tw.tween_callback(ghost.queue_free)
		if i > 0 and (pts[i - 1] as Vector3).distance_to(p) > 0.2:
			beam_line(pts[i - 1] + Vector3(0, 1.4, 0), p + Vector3(0, 1.4, 0), gold, 0.08, 0.6)
	shockwave(from, 3.0, gold)
	shockwave(to, 3.5, gold)
	blink(to, gold)


## Stop the Clock: a great clock face on the ground. The hands race round while it winds up for
## `delay`, then freeze at twelve while time is stopped for `stun`, then it shatters.
func clock_face(pos: Vector3, radius: float, delay: float, stun: float) -> void:
	var gold := Color(1.0, 0.78, 0.32)
	var root := Node3D.new()
	add_child(root)
	root.global_position = Vector3(pos.x, 0.12, pos.z)
	var face := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = radius
	disc.bottom_radius = radius
	disc.height = 0.02
	disc.radial_segments = 48
	face.mesh = disc
	var fm := _unshaded(Color(0.95, 0.85, 0.6), 0.15, 0.2)
	face.material_override = fm
	face.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(face)
	var rim := MeshInstance3D.new()
	var tor := TorusMesh.new()
	tor.inner_radius = radius - 0.25
	tor.outer_radius = radius
	tor.rings = 64
	rim.mesh = tor
	var rm := _unshaded(gold, 4.0)
	rim.material_override = rm
	root.add_child(rim)
	var tick_m := _unshaded(gold, 3.0)
	for k in 12:
		var a := TAU * k / 12.0
		var long := k % 3 == 0
		var tk := Steam.box(root, Vector3(0.18 if long else 0.1, 0.05, radius * (0.16 if long else 0.1)), Vector3(sin(a), 0.03, cos(a)) * radius * (0.82 if long else 0.86), tick_m)
		tk.rotation.y = a
	for k2 in 3:   # little gears turning round the rim
		var a2 := TAU * k2 / 3.0 + 0.5
		var gm := MeshInstance3D.new()
		gm.mesh = Steam.gear_mesh(0.7, 0.12, 12)
		gm.material_override = Steam.brass(1.0)
		root.add_child(gm)
		gm.position = Vector3(sin(a2), 0.1, cos(a2)) * (radius + 0.6)
		var gt := gm.create_tween().set_loops()
		gt.tween_property(gm, "rotation:y", TAU * (1.0 if k2 % 2 == 0 else -1.0), 1.2).as_relative()
	var hands: Array = []
	for hk in 2:
		var pivot := Node3D.new()
		root.add_child(pivot)
		var L := radius * (0.82 if hk == 0 else 0.55)
		Steam.box(pivot, Vector3(0.22 if hk == 0 else 0.34, 0.06, L), Vector3(0, 0.08 + hk * 0.02, L * 0.5), tick_m)
		hands.append(pivot)
	Steam.sphere(root, 0.35, Vector3(0, 0.1, 0), _unshaded(gold, 5.0))
	var spin_t := create_tween()
	spin_t.set_parallel(true)
	spin_t.tween_property(hands[0], "rotation:y", -TAU * 6.0, delay).set_ease(Tween.EASE_OUT)
	spin_t.tween_property(hands[1], "rotation:y", -TAU * 1.5, delay).set_ease(Tween.EASE_OUT)
	var tw := create_tween()
	tw.tween_interval(delay)
	tw.tween_callback(func():
		fm.albedo_color = Color(0.4, 0.33, 0.18, 0.35)
		fm.emission_energy_multiplier = 0.35
		rm.emission_energy_multiplier = 7.0
		_flash_light(pos + Vector3(0, 2.0, 0), gold, 8.0, radius * 2.5, 0.5)
		_burst(pos + Vector3(0, 0.5, 0), _spark_mesh, 50, 1.0, Vector2(2, 6), 180, Color(1, 0.9, 0.6, 1), Color(1, 0.7, 0.3, 0), Vector2(0.5, 1.2), Vector3(0, 2, 0), radius * 0.8))
	tw.tween_interval(stun)
	tw.tween_callback(func():
		_burst(pos + Vector3(0, 0.6, 0), _spark_mesh, 70, 0.8, Vector2(6, 14), 90, Color(1, 0.95, 0.7, 1), Color(1, 0.6, 0.2, 0), Vector2(0.6, 1.3), Vector3(0, -10, 0), radius * 0.7))
	tw.tween_property(fm, "albedo_color:a", 0.0, 0.35)
	tw.parallel().tween_property(root, "scale", Vector3(1.15, 1, 1.15), 0.35)
	tw.tween_callback(root.queue_free)


## A unit frozen in time: a gold glass bubble with two gear rings orbiting it.
func stasis(unit, dur: float) -> void:
	if not is_instance_valid(unit):
		return
	var root := Node3D.new()
	unit.add_child(root)
	var h := maxf(unit.height, 2.6)
	root.position = Vector3(0, h * 0.5, 0)
	var bub := MeshInstance3D.new()
	var sp := SphereMesh.new()
	sp.radius = maxf(unit.radius * 1.4, h * 0.6)
	sp.height = sp.radius * 2.0
	bub.mesh = sp
	var m := _unshaded(Color(1.0, 0.8, 0.4), 0.6, 0.18)
	bub.material_override = m
	bub.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(bub)
	for k in 2:
		var ring := MeshInstance3D.new()
		var tor := TorusMesh.new()
		tor.inner_radius = sp.radius * 1.05
		tor.outer_radius = sp.radius * 1.12
		tor.rings = 48
		ring.mesh = tor
		ring.material_override = _unshaded(Color(1.0, 0.75, 0.3), 4.0)
		ring.rotation = Vector3(0.6 if k == 0 else -0.5, 0, 0.3 if k == 0 else -0.4)
		root.add_child(ring)
		var tw2 := ring.create_tween().set_loops()
		tw2.tween_property(ring, "rotation:y", TAU * (1.0 if k == 0 else -1.0), 2.0).as_relative()
	root.scale = Vector3(0.3, 0.3, 0.3)
	var tw := root.create_tween()
	tw.tween_property(root, "scale", Vector3.ONE, 0.15)
	tw.tween_interval(maxf(0.1, dur - 0.3))
	tw.tween_property(m, "albedo_color:a", 0.0, 0.15)
	tw.tween_callback(root.queue_free)
