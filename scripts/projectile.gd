extends Node3D
## Homing auto-attack shells and linear skillshots.

const D = preload("res://scripts/data.gd")
const Steam = preload("res://scripts/steam.gd")

var game: Node
var src = null
var team := 0
var target = null
var dmg := 0.0
var dtype := 0
var speed := 40.0
var homing := true
var is_ability := false
var dir := Vector3.FORWARD
var range_left := 0.0
var width := 1.0
var pierce := false
var explode := 0.0
var hits := {}
var col := Color.WHITE
var mesh: MeshInstance3D
var light: OmniLight3D
var trail: GPUParticles3D
var rocket := false
var vel := Vector3.ZERO
var age := 0.0
var splash := 0.0           # homing rockets: small AoE on impact (0 = single target)
var rocket_scale := 1.0
var visual_only := false   # barrage rockets: damage is applied by the impact timer
var on_hit: Callable       # optional: called with the unit a linear skillshot hits (Seeker Hook)
var ignore_structures := false

static var _mats := {}
static var _sphere: SphereMesh
static var _smoke_mesh: QuadMesh


func setup(g: Node, s, c: Color, big: bool) -> void:
	game = g
	src = s
	team = s.team
	col = c
	if _sphere == null:
		_sphere = SphereMesh.new()
		_sphere.radius = 0.5
		_sphere.height = 1.0
		_sphere.radial_segments = 10
		_sphere.rings = 6
	mesh = MeshInstance3D.new()
	mesh.mesh = _sphere
	var key := col.to_html()
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = col.lightened(0.6)
		m.emission_enabled = true
		m.emission = col
		m.emission_energy_multiplier = 6.0
		_mats[key] = m
	mesh.material_override = _mats[key]
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh.scale = Vector3(0.35, 0.35, 1.1) if not big else Vector3(0.9, 0.9, 2.2)
	add_child(mesh)
	if big:
		light = OmniLight3D.new()
		light.light_color = col
		light.light_energy = 3.0
		light.omni_range = 7.0
		add_child(light)


## Turn this projectile into a steam rocket: brass body, copper nose, iron fins, a flame and a
## smoke trail. launch_dir is the initial direction (rockets kick upward, then steer in).
func make_rocket(launch_dir: Vector3, sc: float = 1.0) -> void:
	rocket = true
	rocket_scale = sc
	mesh.visible = false
	var body := Node3D.new()
	body.name = "Rocket"
	body.scale = Vector3.ONE * sc
	add_child(body)
	var tube := Steam.cyl(body, 0.16, 0.9, Vector3.ZERO, Steam.brass(), 8)
	tube.rotation.x = PI * 0.5
	var nose := Steam.cyl(body, 0.16, 0.35, Vector3(0, 0, -0.62), Steam.copper(), 8, 0.0)
	nose.rotation.x = -PI * 0.5
	Steam.band(body, 0.17, Vector3(0, 0, -0.2), Steam.iron(), 0.06).rotation.x = PI * 0.5
	for k in 4:
		var fin := Steam.box(body, Vector3(0.03, 0.34, 0.28), Vector3(0, 0, 0.4), Steam.iron())
		fin.rotation.z = k * PI * 0.5
		fin.position = Vector3(sin(k * PI * 0.5) * 0.17, cos(k * PI * 0.5) * 0.17, 0.4)
	var flame := MeshInstance3D.new()
	flame.mesh = _sphere
	flame.material_override = Steam.glow(Color(1.0, 0.65, 0.25), 14.0)
	flame.scale = Vector3(0.3, 0.3, 1.0)
	flame.position = Vector3(0, 0, 0.85)
	body.add_child(flame)
	for mi in body.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if light == null:
		light = OmniLight3D.new()
		add_child(light)
	light.light_color = Color(1.0, 0.6, 0.25)
	light.light_energy = 4.0 * sc
	light.omni_range = 5.0 * sc
	light.position = Vector3(0, 0, 0.7)
	# Smoke trail left in world space.
	if _smoke_mesh == null:
		_smoke_mesh = QuadMesh.new()
		_smoke_mesh.size = Vector2(1.3, 1.3)
		var sm := ShaderMaterial.new()
		sm.shader = preload("res://shaders/smoke.gdshader")
		_smoke_mesh.material = sm
	trail = GPUParticles3D.new()
	trail.amount = 110
	trail.lifetime = 1.1
	trail.local_coords = false
	trail.draw_pass_1 = _smoke_mesh
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, 0, 1)
	pm.spread = 12.0
	pm.initial_velocity_min = 0.5
	pm.initial_velocity_max = 1.5
	pm.gravity = Vector3(0, 0.8, 0)
	pm.scale_min = 0.5 * sc
	pm.scale_max = 0.9 * sc
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0.5))
	curve.add_point(Vector2(1, 2.2))
	var ct := CurveTexture.new()
	ct.curve = curve
	pm.scale_curve = ct
	var g := Gradient.new()
	g.set_color(0, Color(1.0, 0.75, 0.4, 0.8))
	g.add_point(0.15, Color(0.6, 0.55, 0.5, 0.55))
	g.set_color(g.get_point_count() - 1, Color(0.5, 0.48, 0.46, 0.0))
	var gt := GradientTexture1D.new()
	gt.gradient = g
	pm.color_ramp = gt
	trail.process_material = pm
	trail.position = Vector3(0, 0, 0.6)
	trail.visibility_aabb = AABB(Vector3(-40, -10, -40), Vector3(80, 30, 80))
	add_child(trail)
	vel = launch_dir.normalized() * speed * 0.6


func _orient(v: Vector3) -> void:
	if v.length() > 0.01:
		look_at(global_position + v, Vector3.UP if absf(v.normalized().y) < 0.98 else Vector3.RIGHT)


func _rocket_hit(at: Vector3) -> void:
	game.fx.explosion(at, 0.9 * rocket_scale + splash * 0.3, Color(1.0, 0.6, 0.3))
	if trail:
		# Let the smoke hang around after the rocket is gone.
		trail.emitting = false
		var t := trail
		remove_child(t)
		game.add_child(t)
		t.global_position = at
		t.get_tree().create_timer(1.2).timeout.connect(t.queue_free)


## Returns false when finished.
func tick(delta: float) -> bool:
	age += delta
	if rocket and homing:
		if target == null or not is_instance_valid(target) or not target.alive:
			_rocket_hit(global_position)
			return false
		var tp: Vector3 = target.global_position + Vector3(0, target.height * 0.55, 0)
		var to := tp - global_position
		var step := speed * delta
		if to.length() <= step + 0.6:
			game.deal_damage(src if is_instance_valid(src) else null, target, dmg, dtype, is_ability)
			if splash > 0.0:
				for o in game.nearby_units(tp, splash + 2.0):
					if o != target and o.team != team and o.alive and o.targetable() and o.team < 2 and o.kind != 3:
						if Vector2(o.global_position.x - tp.x, o.global_position.z - tp.z).length() <= splash:
							game.deal_damage(src if is_instance_valid(src) else null, o, dmg * 0.35, dtype, is_ability)
			_rocket_hit(tp)
			return false
		# Missile steering: turn rate grows with age so it always connects.
		var turn := 4.0 + age * 22.0
		var desired := to.normalized() * speed
		vel = vel.lerp(desired, clampf(turn * delta, 0.0, 1.0))
		vel = vel.normalized() * minf(speed, vel.length() + speed * 3.0 * delta)
		global_position += vel * delta
		_orient(vel)
		return true
	if homing:
		if target == null or not is_instance_valid(target) or not target.alive:
			return false
		var tp: Vector3 = target.global_position + Vector3(0, target.height * 0.55, 0)
		var to := tp - global_position
		var step := speed * delta
		if to.length() <= step + 0.3:
			game.deal_damage(src if is_instance_valid(src) else null, target, dmg, dtype, is_ability)
			game.fx.melee_hit(tp, col)
			return false
		global_position += to.normalized() * step
		look_at(tp, Vector3.UP)
		return true
	# Linear skillshot
	var step2 := speed * delta
	global_position += dir * step2
	if rocket:
		var side := Vector3(-dir.z, 0, dir.x)
		var wob := side * sin(age * 18.0) * 0.06 + Vector3(0, cos(age * 14.0) * 0.04, 0)
		global_position += wob
		_orient(dir + wob * 4.0)
	range_left -= step2
	for o in ([] if visual_only else game.nearby_units(global_position, width + 4.0)):
		if hits.has(o) or o.team == team or not o.alive or not o.targetable():
			continue
		if ignore_structures and o.kind == 2:
			continue
		var d := Vector2(o.global_position.x - global_position.x, o.global_position.z - global_position.z).length()
		if d <= width + o.radius:
			hits[o] = true
			if explode > 0.0:
				_detonate()
				return false
			game.deal_damage(src if is_instance_valid(src) else null, o, dmg, dtype, true)
			game.fx.explosion(o.global_position + Vector3(0, 1.2, 0), 1.0, col)
			if on_hit.is_valid():
				on_hit.call(o)
			if rocket and not pierce:
				_rocket_hit(o.global_position + Vector3(0, 1.2, 0))
			if not pierce:
				return false
	if range_left <= 0.0:
		if explode > 0.0:
			_detonate()
		elif rocket:
			_rocket_hit(global_position)
		return false
	return true


func _detonate() -> void:
	var p := global_position
	p.y = 0
	for o in game.nearby_units(p, explode + 3.0):
		if o.team == team or not o.alive or not o.targetable():
			continue
		if Vector2(o.global_position.x - p.x, o.global_position.z - p.z).length() <= explode + o.radius:
			game.deal_damage(src if is_instance_valid(src) else null, o, dmg, dtype, true)
	game.fx.explosion(global_position, explode * 0.8, Color(1.0, 0.6, 0.3) if rocket else col)
	game.fx.shockwave(p, explode, col)
	if rocket:
		_rocket_hit(global_position)
