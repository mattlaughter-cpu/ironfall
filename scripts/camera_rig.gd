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


func look_at_point(p: Vector3) -> void:
	focus = Vector3(p.x, 0, p.z)
	_apply(0.0)


func add_shake(a: float) -> void:
	_shake = minf(1.5, _shake + a)


func _process(delta: float) -> void:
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
		return
	var vs := get_viewport().get_visible_rect().size
	var sp := camera.unproject_position(p) / vs
	var depth := (p - camera.global_position).dot(-camera.global_basis.z)
	RenderingServer.global_shader_parameter_set("cutaway_screen", sp)
	RenderingServer.global_shader_parameter_set("cutaway_depth", depth)
	RenderingServer.global_shader_parameter_set("cutaway_radius", 0.13 / zoom)


func _apply(delta: float) -> void:
	var pitch := deg_to_rad(PITCH_DEG)
	var d := DIST * zoom
	var pos := focus + Vector3(0, sin(pitch) * d, cos(pitch) * d)
	var off := Vector3.ZERO
	if _shake > 0.0:
		off = Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * _shake * 0.6
		_shake = maxf(0.0, _shake - delta * 2.5)
	camera.global_position = pos + off
	camera.look_at(focus + off * 0.5, Vector3.UP)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom = clampf(zoom - 0.07, 0.6, 1.35)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom = clampf(zoom + 0.07, 0.6, 1.35)
