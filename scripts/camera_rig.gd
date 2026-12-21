extends Node3D
## League-style camera: locked follow (Y toggles), edge pan when unlocked, hold Space to snap,
## scroll to zoom, screen shake.

const D = preload("res://scripts/data.gd")

var game: Node
var camera: Camera3D
var follow = null
var locked := true
var focus := Vector3.ZERO
var zoom := 1.0
var _shake := 0.0
var edge_pan := true
const PITCH_DEG := 57.0
const DIST := 50.0
const EDGE := 10.0
const PAN_SPEED := 70.0
var pan_speed := PAN_SPEED   # live setting (controls menu)


func _ready() -> void:
	camera = Camera3D.new()
	camera.fov = 36.0
	camera.far = 520.0
	camera.near = 0.5
	add_child(camera)
	camera.current = true
	_atmosphere()


var _atmos: Node3D

## Drifting ash and a few rising embers around the view, simulated in world space so the city
## reads as still smouldering. Follows the camera focus; particles stay where they were spawned.
func _atmosphere() -> void:
	_atmos = Node3D.new()
	_atmos.top_level = true
	add_child(_atmos)
	_atmos.add_child(_drift(240, 10.0, Vector3(28, 5, 20), 7.0, Vector3(0.35, -0.3, 0.2), 0.085,
		Color(0.62, 0.6, 0.58, 0.55), 0.0))
	_atmos.add_child(_drift(46, 6.0, Vector3(26, 3, 18), 2.5, Vector3(0.2, 0.32, 0.1), 0.06,
		Color(1.0, 0.5, 0.16, 0.9), 3.5))


func _drift(amount: int, life: float, extents: Vector3, y: float, wind: Vector3, size: float, col: Color, glow: float) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = life
	p.preprocess = life
	p.local_coords = false
	p.position = Vector3(0, y, 0)
	p.visibility_aabb = AABB(Vector3(-40, -12, -30), Vector3(80, 30, 60))
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = extents
	pm.direction = wind.normalized()
	pm.spread = 40.0
	pm.initial_velocity_min = 0.1
	pm.initial_velocity_max = 0.5
	pm.gravity = wind
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 1.2
	pm.turbulence_noise_scale = 6.0
	pm.turbulence_influence_min = 0.05
	pm.turbulence_influence_max = 0.15
	pm.scale_min = 0.5
	pm.scale_max = 1.4
	pm.angle_min = 0.0
	pm.angle_max = 360.0
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 0))
	g.set_color(1, Color(1, 1, 1, 0))
	g.add_point(0.2, Color(1, 1, 1, 1))
	g.add_point(0.8, Color(1, 1, 1, 1))
	var gt := GradientTexture1D.new()
	gt.gradient = g
	pm.color_ramp = gt
	p.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED if glow > 0.0 else BaseMaterial3D.SHADING_MODE_PER_PIXEL
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_color = col
	m.roughness = 1.0
	if glow > 0.0:
		m.emission_enabled = true
		m.emission = Color(col.r, col.g, col.b)
		m.emission_energy_multiplier = glow
	q.material = m
	p.draw_pass_1 = q
	return p


func look_at_point(p: Vector3) -> void:
	focus = Vector3(p.x, 0, p.z)
	_apply(0.0)


func add_shake(a: float) -> void:
	_shake = minf(1.5, _shake + a)


func _process(delta: float) -> void:
	if _fly >= 0.0:
		_fly += delta
		var k := smoothstep(0.0, FLY_SECS, _fly)
		var look := Vector3.ZERO.lerp(_fly_to, k)
		var pitch := deg_to_rad(lerpf(32.0, float(pitch_deg), k))
		var d := lerpf(168.0, DIST * zoom, k)
		var pos := look + Vector3(0, sin(pitch) * d, cos(pitch) * d)
		camera.global_position = pos
		camera.look_at(look, Vector3.UP)
		focus = look
		if _fly >= FLY_SECS:
			_fly = -1.0
		return
	if _atmos:
		_atmos.global_position = focus
	var vp := get_viewport()
	if follow != null and is_instance_valid(follow) and follow.alive and (locked or Input.is_physical_key_pressed(KEY_SPACE)):
		focus = focus.lerp(Vector3(follow.global_position.x, 0, follow.global_position.z), 1.0 - exp(-delta * 12.0))
	elif not locked or (follow != null and not follow.alive):
		var mp := vp.get_mouse_position()
		var size := vp.get_visible_rect().size
		var pan := Vector3.ZERO
		if edge_pan and DisplayServer.window_is_focused() and mp.x >= 0 and mp.y >= 0 and mp.x <= size.x and mp.y <= size.y:
			if mp.x < EDGE: pan.x -= 1
			if mp.x > size.x - EDGE: pan.x += 1
			if mp.y < EDGE: pan.z -= 1
			if mp.y > size.y - EDGE: pan.z += 1
		if Input.is_physical_key_pressed(KEY_LEFT): pan.x -= 1
		if Input.is_physical_key_pressed(KEY_RIGHT): pan.x += 1
		if Input.is_physical_key_pressed(KEY_UP): pan.z -= 1
		if Input.is_physical_key_pressed(KEY_DOWN): pan.z += 1
		focus += pan.normalized() * pan_speed * zoom * delta if pan != Vector3.ZERO else Vector3.ZERO
	_update_cutaway()
	focus.x = clampf(focus.x, -D.MAP_HALF, D.MAP_HALF)
	focus.z = clampf(focus.z, -D.MAP_HALF + 8.0, D.MAP_HALF + 8.0)
	_apply(delta)


func _update_cutaway() -> void:
	if follow == null or not is_instance_valid(follow):
		RenderingServer.global_shader_parameter_set("cutaway_radius", 0.0)
		return
	var p: Vector3 = follow.global_position + Vector3(0, 1.5, 0)
	if camera.is_position_behind(p):
		RenderingServer.global_shader_parameter_set("cutaway_radius", 0.0)
		return
	var vs := get_viewport().get_visible_rect().size
	var sp := camera.unproject_position(p) / vs
	if sp.x < -0.05 or sp.x > 1.05 or sp.y < -0.05 or sp.y > 1.05:
		RenderingServer.global_shader_parameter_set("cutaway_radius", 0.0)
		return
	var depth := (p - camera.global_position).dot(-camera.global_basis.z)
	RenderingServer.global_shader_parameter_set("cutaway_screen", sp)
	RenderingServer.global_shader_parameter_set("cutaway_depth", depth)
	RenderingServer.global_shader_parameter_set("cutaway_radius", 0.13 / zoom)


var pitch_deg := PITCH_DEG   # debug staging (--campitch) lowers it for close-up model shots
var lift := 0.0              # raises the look-at point (low-angle shots aim at the chest, not the feet)
var _fly := -1.0
var _fly_to := Vector3.ZERO

## Sweep from a high view of the whole city down to the player's spawn. Skipped for screenshots and bots.
const FLY_SECS := 5.4

## Returns the match-time when the spin finishes, or 0 when the spin is skipped (shots, bots, headless).
func begin_flyin(target: Vector3) -> float:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out") or a.begins_with("--sim") or a == "--botplayer" or a.begins_with("--shot"):
			return 0.0
	if DisplayServer.get_name() == "headless":
		return 0.0
	_fly = 0.0
	_fly_to = Vector3(target.x, 0, target.z)
	locked = true
	return FLY_SECS


func _apply(delta: float) -> void:
	var pitch := deg_to_rad(pitch_deg)
	var d := DIST * zoom
	var f := focus + Vector3(0, lift, 0)
	var pos := f + Vector3(0, sin(pitch) * d, cos(pitch) * d)
	var off := Vector3.ZERO
	if _shake > 0.0:
		off = Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * _shake * 0.6
		_shake = maxf(0.0, _shake - delta * 2.5)
	camera.global_position = pos + off
	camera.look_at(f + off * 0.5, Vector3.UP)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom = clampf(zoom - 0.07, 0.6, 1.35)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom = clampf(zoom + 0.07, 0.6, 1.35)
