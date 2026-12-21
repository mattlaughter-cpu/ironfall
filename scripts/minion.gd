extends "res://scripts/unit.gd"
## Lane minion: marches its lane's waypoints, fights whatever is nearest, and answers
## "call for help" when an enemy hero attacks an allied hero nearby (League rules).

const TEAM_SHADER := preload("res://shaders/team.gdshader")
const MODELS := {"melee": "enemy-ufo-a", "ranged": "enemy-ufo-b-weapon", "siege": "enemy-ufo-c-weapon", "super": "enemy-ufo-d-weapon"}
const SCALES := {"melee": 2.0, "ranged": 2.0, "siege": 2.8, "super": 3.6}

var mtype := "melee"
var splash_radius := 0.0   # super drone rockets burst for area damage
var lane := "mid"
var waypoints: Array = []
var wp_i := 0
var aggro_t := 0.0
var _bob := 0.0
var _crown: Node3D     # super drone: brass halo, rocket pods and a red core, bobs with the hull
var _halo: Node3D
var _gate_t := 0.0
var _gate_done := false   # already got this lane's gate shield on this run
static var _mats := {}


func setup_minion(t: int, type: String, lane_name: String, pts: Array, g: Node, wave_scale: float) -> void:
	team = t
	kind = Kind.MINION
	mtype = type
	lane = lane_name
	waypoints = pts
	var s: Dictionary = D.MINIONS[type]
	display_name = type.capitalize() + " drone"
	max_hp = s.hp * wave_scale
	ad = s.ad * (1.0 + (wave_scale - 1.0) * 0.6)
	armor = s.armor
	attack_speed = s["as"]
	attack_range = s.range
	move_speed = s.speed
	# The super drone is a rocket gunner: it hangs back and lobs small splash rockets.
	melee = type == "melee"
	gold_value = s.gold
	xp_value = s.xp
	radius = 0.75 if type != "siege" and type != "super" else 1.1
	height = 2.0
	sight = 13.0
	projectile_speed = 30.0 if type == "super" else 38.0
	splash_radius = float(s.get("splash", 0.0))
	_bob = randf() * TAU
	setup(g)
	_build_model()


func _build_model() -> void:
	model = load("res://assets/td/%s.glb" % MODELS[mtype]).instantiate()
	model.scale = Vector3.ONE * SCALES[mtype]
	model.position.y = 0.9
	add_child(model)
	var key := "%d" % team
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		var src: Material = (mi as MeshInstance3D).mesh.surface_get_material(0)
		var tex: Texture2D = src.albedo_texture if src is BaseMaterial3D else null
		if tex == null:
			continue
		if not _mats.has(key):
			var m := ShaderMaterial.new()
			m.shader = TEAM_SHADER
			preload("res://scripts/tex.gd").detail(m)
			m.set_shader_parameter("albedo_tex", tex)
			m.set_shader_parameter("team_color", D.TEAM_COLORS[team])
			m.set_shader_parameter("glow", 1.6)
			_mats[key] = m
		(mi as MeshInstance3D).material_override = _mats[key]
	if mtype == "super":
		_build_super_gear()
	collect_flash_meshes()


func _build_super_gear() -> void:
	var Steam := preload("res://scripts/steam.gd")
	_crown = Node3D.new()
	add_child(_crown)
	var gold := Steam.brass(0.5)
	var iron := Steam.iron(0.5)
	var red := Steam.glow(Color(1.0, 0.2, 0.08), 1.4)
	var tc: Color = D.TEAM_COLORS[team]
	var teamglow := Steam.glow(tc, 1.2)
	# Spinning halo ring over the hull with team-coloured studs, so it reads from across the lane.
	_halo = Node3D.new()
	_halo.position = Vector3(0, 3.8, 0)
	_crown.add_child(_halo)
	for i in 14:
		var a := TAU * float(i) / 14.0
		var stud := Steam.box(_halo, Vector3(0.6, 0.16, 0.2), Vector3(cos(a), 0, sin(a)) * 2.3, gold if i % 2 == 0 else teamglow)
		stud.rotation.y = -a
	# Twin rocket pods on the flanks, rockets showing in the tubes.
	for sx in [-1.0, 1.0]:
		var pod := Node3D.new()
		pod.position = Vector3(sx * 2.0, 2.0, 0.3)
		_crown.add_child(pod)
		Steam.box(pod, Vector3(0.8, 0.8, 1.8), Vector3.ZERO, iron)
		for ox in [-0.25, 0.25]:
			for oy in [-0.25, 0.25]:
				var tube := Steam.cyl(pod, 0.14, 0.4, Vector3(ox * 0.7, oy * 0.7, 1.0), red, 8)
				tube.rotation.x = PI * 0.5
		Steam.box(pod, Vector3(0.9, 0.14, 1.9), Vector3(0, 0.46, 0), gold)
	# Red core lamp on top.
	Steam.sphere(_crown, 0.4, Vector3(0, 3.3, 0), red)


## Winning the lane-gate fight pays off: this team's minions that march through the gate they hold
## get a 10% max-HP shield.
func _gate_shield(delta: float) -> void:
	_gate_t -= delta
	if _gate_t > 0.0 or lane == "mid" or game == null or game.get("gates") == null:
		return
	_gate_t = 0.4
	for g in game.gates.gates:
		if str(g.lane) != lane:
			continue
		var d := Vector2(global_position.x - g.pos.x, global_position.z - g.pos.z).length()
		if d > 30.0:
			_gate_done = false
		elif d < 11.0 and not _gate_done and g.state == "open" and int(g.owner) == team:
			_gate_done = true
			add_shield(max_hp * 0.10, 12.0)
			if game.get("fx"):
				game.fx.shield_bubble(self, 1.6, D.TEAM_COLORS[team])


func tick(delta: float) -> void:
	super.tick(delta)
	if alive:
		_gate_shield(delta)
	if model and alive:
		_bob += delta * 3.0
		model.position.y = 0.9 + sin(_bob) * 0.15
		if _crown:
			_crown.position.y = sin(_bob) * 0.15
			_halo.rotation.y += delta * 1.6


func puppet_tick(delta: float) -> void:
	super.puppet_tick(delta)
	if model and alive:
		_bob += delta * 3.0
		model.position.y = 0.9 + sin(_bob) * 0.15
		if _crown:
			_crown.position.y = sin(_bob) * 0.15
			_halo.rotation.y += delta * 1.6


func _think(delta: float) -> void:
	aggro_t -= delta
	if target != null and aggro_t > 0.0 and is_instance_valid(target) and target.alive:
		return
	aggro_t = 0.4
	var best = null
	var best_score := INF
	for o in game.nearby_units(global_position, sight):
		if not can_target(o):
			continue
		var d := edge_dist(o)
		# Priority: enemy hero hitting our hero > minions > heroes > structures.
		var pri := 2.0
		if o.kind == Kind.MINION:
			pri = 1.0
		elif o.kind == Kind.HERO:
			pri = 2.0
			if game.time - o.get_meta("hit_ally_hero_t", -100.0) < 2.0:
				pri = 0.0
		elif o.kind == Kind.STRUCTURE:
			pri = 3.0
		elif o.kind == Kind.CAMP:
			continue
		var score := pri * 100.0 + d
		if score < best_score:
			best_score = score
			best = o
	if best != null:
		if best != target:
			order_attack_keep_lane(best)
		return
	target = null
	_march()


func order_attack_keep_lane(o) -> void:
	target = o
	windup = -1.0


func _march() -> void:
	if wp_i >= waypoints.size():
		return
	var wp: Vector3 = waypoints[wp_i]
	if Vector2(global_position.x, global_position.z).distance_to(Vector2(wp.x, wp.z)) < 4.0:
		wp_i += 1
		if wp_i >= waypoints.size():
			return
		wp = waypoints[wp_i]
	if not has_goal or move_goal.distance_to(wp) > 1.0:
		_set_goal(wp + Vector3(randf_range(-2.0, 2.0), 0, randf_range(-2.0, 2.0)))


func die(killer) -> void:
	if not alive or not net_may_die():
		return
	super.die(killer)
	game.fx.explosion(global_position + Vector3(0, 1, 0), 1.2 if mtype != "siege" else 2.2, D.TEAM_COLORS[team])
	queue_free()
