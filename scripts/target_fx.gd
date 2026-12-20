extends Node3D
## Shows who the player is attacking: a turning gear ring on the ground under the target and a
## glowing halo (fresnel rim + inverted-hull outline) on every mesh of the target's model. Enemies
## the mouse is over get a fainter halo, so it's clear what a right-click would hit.

const RING := preload("res://shaders/target_ring.gdshader")
const GLOW := preload("res://shaders/target_glow.gdshader")
const OUTLINE := preload("res://shaders/target_outline.gdshader")
const Unit = preload("res://scripts/unit.gd")

const ENEMY := Color(1.0, 0.32, 0.12)

var game
var _ring: MeshInstance3D
var _ring_mat: ShaderMaterial
var _strong: ShaderMaterial   # glow + outline for the target
var _weak: ShaderMaterial     # fainter, for the hovered enemy
var _cur = null               # unit currently showing the ring
var _glowing := {}            # unit -> [GeometryInstance3D] we put an overlay on
var _pop := 0.0
var _rescan := 0.0


func _ready() -> void:
	_ring = MeshInstance3D.new()
	var q := PlaneMesh.new()
	q.size = Vector2(1, 1)
	_ring.mesh = q
	_ring_mat = ShaderMaterial.new()
	_ring_mat.shader = RING
	_ring_mat.render_priority = 2
	_ring_mat.set_shader_parameter("color", ENEMY)
	_ring.material_override = _ring_mat
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring.top_level = true
	_ring.visible = false
	add_child(_ring)
	_strong = _glow_mat(1.0, 0.1)
	_weak = _glow_mat(0.45, 0.06)


func _glow_mat(k: float, width: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = GLOW
	m.set_shader_parameter("color", ENEMY)
	m.set_shader_parameter("strength", k)
	var o := ShaderMaterial.new()
	o.shader = OUTLINE
	o.set_shader_parameter("color", ENEMY)
	o.set_shader_parameter("strength", k * 0.8)
	o.set_shader_parameter("width", width)
	m.next_pass = o
	return m


func _shown(u) -> bool:
	return u != null and is_instance_valid(u) and u.alive and u.visible and u.is_inside_tree()


func _process(delta: float) -> void:
	var p = game.player if game else null
	var tgt = null
	var hov = null
	if p != null and is_instance_valid(p) and p.alive:
		tgt = p.shown_target if p.net_remote() else p.target
		if not _shown(tgt) or not p.is_enemy(tgt):
			tgt = null
		hov = game.hovered
		if not _shown(hov) or not p.is_enemy(hov) or hov == tgt:
			hov = null
	# Ring.
	if tgt != _cur:
		_cur = tgt
		_pop = 1.0
	_pop = maxf(0.0, _pop - delta * 6.0)
	_ring.visible = tgt != null
	if tgt != null:
		# Outer teeth sit well outside the unit's footprint so the gear shows round its feet from the
		# camera's angle rather than hiding underneath the model.
		var r: float = tgt.radius * 1.35 + (2.2 if tgt.kind == Unit.Kind.STRUCTURE else 1.5)
		_ring.global_position = Vector3(tgt.global_position.x, 0.14, tgt.global_position.z)
		_ring.scale = Vector3(r * 2.0, 1, r * 2.0)
		_ring_mat.set_shader_parameter("pop", _pop * _pop)
	# Halos.
	_rescan -= delta
	var want := {}
	if tgt != null:
		want[tgt] = _strong
	if hov != null:
		want[hov] = _weak
	for u in _glowing.keys():
		if not want.has(u) or _rescan < 0.0:
			_clear(u)
	for u in want:
		if not _glowing.has(u):
			_apply(u, want[u])
	if _rescan < 0.0:
		_rescan = 0.5   # parts swap when items are bought; re-collect the meshes now and then


func _apply(u, m: Material) -> void:
	var list: Array = []
	for n in u.find_children("*", "GeometryInstance3D", true, false):
		var gi := n as GeometryInstance3D
		if gi is GPUParticles3D or gi is CPUParticles3D or not gi.visible:
			continue
		if gi.material_overlay != null:
			continue
		# Skip flat cards (health bars, decals, shadows) and big glow sprites.
		if gi is MeshInstance3D and ((gi as MeshInstance3D).mesh is QuadMesh or (gi as MeshInstance3D).mesh is PlaneMesh):
			continue
		gi.material_overlay = m
		list.append(gi)
	_glowing[u] = list


func _clear(u) -> void:
	for gi in _glowing[u]:
		if is_instance_valid(gi):
			gi.material_overlay = null
	_glowing.erase(u)


func _exit_tree() -> void:
	for u in _glowing.keys():
		_clear(u)
