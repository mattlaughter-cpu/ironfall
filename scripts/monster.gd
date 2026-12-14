extends "res://scripts/unit.gd"
## Neutral jungle monster: idle at its camp, fights whoever hits it, leashes home and resets.

const TEAM_SHADER := preload("res://shaders/team.gdshader")

var ctype := "scrap"
var home := Vector3.ZERO
var camp = null               # camp record dict in game
var leash := 16.0
var aggro = null
var resetting := false
var _bob := 0.0
static var _mat: ShaderMaterial


func setup_monster(type: String, pos: Vector3, c, g: Node) -> void:
	team = D.TEAM_NEUTRAL
	kind = Kind.CAMP
	ctype = type
	camp = c
	home = pos
	var s: Dictionary = D.CAMPS[type]
	display_name = s.name
	max_hp = s.hp
	ad = s.ad
	armor = s.armor
	attack_speed = 0.8 if type != "boss" else 0.6
	attack_range = 3.0 * s.size
	move_speed = 7.0
	melee = type == "scrap" or type == "boss"
	gold_value = s.gold
	xp_value = s.xp
	radius = 0.9 * s.size
	height = 2.2 * s.size
	sight = 10.0
	leash = 24.0 if type == "boss" else 16.0
	projectile_speed = 30.0
	_bob = randf() * TAU
	setup(g)
	_build_model(s.size)


func _build_model(size: float) -> void:
	var path = {"scrap": "enemy-ufo-a", "sentry": "enemy-ufo-c-weapon", "buff": "enemy-ufo-d-weapon", "boss": "enemy-ufo-b-weapon"}[ctype]
	model = load("res://assets/td/%s.glb" % path).instantiate()
	model.scale = Vector3.ONE * 2.2 * size
	model.position.y = 1.0 * size
	add_child(model)
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		var src: Material = (mi as MeshInstance3D).mesh.surface_get_material(0)
		if src is BaseMaterial3D and src.albedo_texture:
			if _mat == null:
				_mat = ShaderMaterial.new()
				_mat.shader = TEAM_SHADER
				preload("res://scripts/tex.gd").detail(_mat)
				_mat.set_shader_parameter("albedo_tex", src.albedo_texture)
				_mat.set_shader_parameter("team_color", D.TEAM_COLORS[D.TEAM_NEUTRAL])
				_mat.set_shader_parameter("glow", 1.8)
			(mi as MeshInstance3D).material_override = _mat
	collect_flash_meshes()
	if ctype == "boss":
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.6, 0.2)
		l.light_energy = 3.0
		l.omni_range = 16.0
		l.position.y = 5
		add_child(l)


func is_enemy(o) -> bool:
	if o == null or o == self or not is_instance_valid(o) or not o.alive:
		return false
	return o.team != D.TEAM_NEUTRAL


func can_target(o) -> bool:
	return is_enemy(o)


func tick(delta: float) -> void:
	super.tick(delta)
	if model and alive:
		_bob += delta * 2.0
		model.position.y = (1.0 + sin(_bob) * 0.12) * D.CAMPS[ctype].size


func puppet_tick(delta: float) -> void:
	super.puppet_tick(delta)
	if model and alive:
		_bob += delta * 2.0
		model.position.y = (1.0 + sin(_bob) * 0.12) * D.CAMPS[ctype].size


func take_damage(amount: float, src) -> float:
	if resetting:
		return 0.0
	if src != null and is_instance_valid(src) and src.alive and (aggro == null or not is_instance_valid(aggro) or not aggro.alive):
		aggro = src
		# The whole camp joins in.
		if camp != null:
			for m in camp.members:
				if is_instance_valid(m) and m.alive and m != self and (m.aggro == null or not is_instance_valid(m.aggro)):
					m.aggro = src
	return super.take_damage(amount, src)


func _think(delta: float) -> void:
	if resetting:
		target = null
		if not has_goal:
			_set_goal(home)
		if flat_pos().distance_to(Vector2(home.x, home.z)) < 1.5:
			resetting = false
			has_goal = false
		hp = minf(max_hp, hp + max_hp * 0.25 * delta)
		return
	if aggro != null and (not is_instance_valid(aggro) or not aggro.alive):
		aggro = null
	if aggro == null:
		target = null
		if flat_pos().distance_to(Vector2(home.x, home.z)) > 1.5 and not has_goal:
			_set_goal(home)
		if game.time - last_damaged_t > 3.0:
			hp = minf(max_hp, hp + max_hp * 0.05 * delta)
		return
	if flat_pos().distance_to(Vector2(home.x, home.z)) > leash or aggro.flat_pos().distance_to(Vector2(home.x, home.z)) > leash + 4.0:
		aggro = null
		resetting = true
		_set_goal(home)
		return
	target = aggro


func die(killer) -> void:
	if not alive or not net_may_die():
		return
	super.die(killer)
	game.fx.explosion(global_position + Vector3(0, 1.2, 0), 2.0 * D.CAMPS[ctype].size, Color(1.0, 0.65, 0.2))
	visible = false
