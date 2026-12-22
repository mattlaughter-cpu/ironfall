extends Node3D
## Base for every combat entity: heroes, minions, structures, jungle monsters.
## Movement follows navmesh paths; combat resolves through game.deal_damage().

const D = preload("res://scripts/data.gd")
const RING_SHADER := preload("res://shaders/ring.gdshader")

enum Kind { HERO, MINION, STRUCTURE, CAMP }
enum DmgType { PHYSICAL, MAGIC, TRUE }

var game: Node = null
var kind: int = Kind.MINION
var team: int = D.TEAM_BLUE
var display_name := ""
var radius := 1.0             # body radius for collision-ish spacing and picking
var height := 3.0
var sight := 16.0

# Stats (final, after level + items + buffs; heroes recompute these)
var max_hp := 100.0
var hp := 100.0
var ad := 10.0
var ap := 0.0
var armor := 0.0
var attack_speed := 1.0       # attacks per second
var attack_range := 2.5
var move_speed := 6.0
var hp_regen := 0.0
var lifesteal := 0.0
var phys_vamp := 0.0     # fraction of physical damage dealt (attacks and abilities) returned as health
var spell_vamp := 0.0    # fraction of ability damage dealt returned as health
var thorns := 0.0        # fraction of damage taken reflected at the attacker
var melee := true
var ghosts_minions := false   # walks straight through minions: neither side shoves the other
var projectile_speed := 40.0

var alive := true
var target = null             # Unit
var attack_cd := 0.0
var windup_frac := 0.3       # wind-up as a fraction of the attack interval (lower = shot leaves sooner)
var windup := -1.0            # >=0 while an attack is winding up
var move_goal := Vector3.ZERO
var has_goal := false
var path := PackedVector3Array()
var path_i := 0
var _unstuck_t := 1.2
var repath_t := 0.0
var facing := 0.0
var stun_t := 0.0
var silence_t := 0.0          # silenced: no abilities
var root_t := 0.0             # rooted: cannot move or dash, can still attack
var slows: Array = []         # [{amt, t}]
var shield := 0.0
var _air_t := 0.0        # knock-up: time left airborne, total, peak height and the ground y
var _air_dur := 0.0
var _air_h := 0.0
var _air_y0 := 0.0
var shield_t := 0.0
var buffs := {}               # name -> {t: float, ...}
var recent_hero_hits := {}    # hero -> time of last damage (assists)
var gold_value := 0
var xp_value := 0
var visible_to := [true, true, true]
var last_damaged_t := -100.0
var spawn_t := 0.0

var model: Node3D
var ring: MeshInstance3D
var anim: AnimationPlayer
var _flash_meshes: Array = []
var _flash := 0.0

# --- Online play (see net.gd). The host simulates; clients show puppets driven by snapshots. ---
var net_id := -1
var net_pos := Vector3.INF      # last position the host reported
var net_face := 0.0
var _net_die_ok := false        # a client may only kill a puppet when the host says so
var _net_last := Vector3.INF
var _net_speed := 0.0
var _net_atk := 0.0             # seconds left of a replayed attack animation


func setup(g: Node) -> void:
	game = g
	hp = max_hp
	_make_ring()


func _make_ring() -> void:
	ring = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(radius * 2.6, radius * 2.6)
	q.orientation = PlaneMesh.FACE_Y
	ring.mesh = q
	var m := ShaderMaterial.new()
	m.shader = RING_SHADER
	var col: Color = D.TEAM_COLORS[team]
	m.set_shader_parameter("color", Color(col.r, col.g, col.b, 0.85))
	m.set_shader_parameter("thickness", 0.12)
	ring.material_override = m
	ring.position.y = 0.12
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ring)


func is_enemy(o) -> bool:
	if o == null or o == self or not is_instance_valid(o) or not o.alive:
		return false
	return o.team != team


func can_target(o) -> bool:
	return is_enemy(o) and o.visible_to[team] and o.targetable()


func targetable() -> bool:
	return alive


func flat_pos() -> Vector2:
	return Vector2(global_position.x, global_position.z)


func dist_to(o) -> float:
	return flat_pos().distance_to(o.flat_pos())


func edge_dist(o) -> float:
	return maxf(0.0, dist_to(o) - radius - o.radius)


func in_attack_range(o) -> bool:
	return edge_dist(o) <= attack_range


func speed_now() -> float:
	if root_t > 0.0:
		return 0.0
	var s := move_speed
	var worst := 0.0
	for sl in slows:
		worst = maxf(worst, sl.amt)
	return s * (1.0 - worst)


func is_stunned() -> bool:
	return stun_t > 0.0


# ---------------------------------------------------------------------------------------------
# Orders
# ---------------------------------------------------------------------------------------------

func order_move(p: Vector3) -> void:
	if root_t > 0.0:
		return
	target = null
	windup = -1.0
	_set_goal(p)


func order_attack(o) -> void:
	if o != target:
		windup = -1.0
	target = o
	has_goal = false


func stop() -> void:
	target = null
	has_goal = false
	windup = -1.0
	path = PackedVector3Array()


func _set_goal(p: Vector3) -> void:
	p.y = 0
	move_goal = p
	has_goal = true
	_repath()


func _repath() -> void:
	var map_rid: RID = game.get_world_3d().navigation_map
	var from := global_position
	from.y = 0
	path = NavigationServer3D.map_get_path(map_rid, from, move_goal, true)
	path_i = 1 if path.size() > 1 else 0
	repath_t = 0.6


# ---------------------------------------------------------------------------------------------
# Per-frame
# ---------------------------------------------------------------------------------------------

func tick(delta: float) -> void:
	if not alive:
		return
	if kind != Kind.STRUCTURE:
		_unstuck_t -= delta
		if _unstuck_t <= 0.0:
			_unstuck_t = 3.0
			_escape_building()
	_tick_status(delta)
	if is_stunned():
		windup = -1.0
		_play_idle()
		return
	_think(delta)
	attack_cd = maxf(0.0, attack_cd - delta)
	if target != null and (not is_instance_valid(target) or not target.alive or not target.targetable() or not target.visible_to[team]):
		target = null
		windup = -1.0
	if target != null:
		if in_attack_range(target):
			path = PackedVector3Array()
			_face(target.global_position, delta)
			_attack_step(delta)
		else:
			windup = -1.0
			_chase(delta)
	elif has_goal:
		_follow_path(delta)
	else:
		_play_idle()


func _tick_status(delta: float) -> void:
	if _air_t > 0.0:
		_air_t = maxf(0.0, _air_t - delta)
		var k := 1.0 - _air_t / maxf(_air_dur, 0.01)
		global_position.y = _air_y0 + sin(k * PI) * _air_h
	stun_t = maxf(0.0, stun_t - delta)
	silence_t = maxf(0.0, silence_t - delta)
	root_t = maxf(0.0, root_t - delta)
	for i in range(slows.size() - 1, -1, -1):
		if slows[i].has("steps"):
			slows[i].age += delta
			var stp: Array = slows[i].steps
			slows[i].amt = float(stp[mini(int(slows[i].age / float(slows[i].step_t)), stp.size() - 1)])
		slows[i].t -= delta
		if slows[i].t <= 0:
			slows.remove_at(i)
	if shield_t > 0:
		shield_t -= delta
		if shield_t <= 0:
			shield = 0.0
	for k in buffs.keys():
		buffs[k].t -= delta
		if buffs[k].t <= 0:
			buffs.erase(k)
			_on_buff_end(k)
	if hp < max_hp:
		hp = minf(max_hp, hp + hp_regen * delta)
	if _flash > 0:
		_flash -= delta
		_set_flash(maxf(_flash, 0.0) * 6.0)


func _on_buff_end(_k: String) -> void:
	pass


## Subclasses override to pick targets (minions, towers, bots).
func _think(_delta: float) -> void:
	pass


func _attack_step(delta: float) -> void:
	if windup < 0.0:
		if attack_cd <= 0.0:
			windup = 0.0
			_play_attack()
			var nm = game.get("net")
			if nm != null and nm.is_host():
				nm.ev("atk", [net_id, target.net_id if target != null else -1])
		else:
			_play_idle()
		return
	windup += delta
	var wind_time := windup_frac / maxf(attack_speed, 0.2)
	if windup >= wind_time:
		windup = -1.0
		attack_cd = 1.0 / maxf(attack_speed, 0.1)
		_release_attack(target)


func _release_attack(t) -> void:
	if t == null or not is_instance_valid(t) or not t.alive:
		return
	if melee:
		game.deal_damage(self, t, ad, DmgType.PHYSICAL, false)
		game.fx.melee_hit(t.global_position + Vector3(0, t.height * 0.5, 0), D.TEAM_COLORS[team])
		if game.get("sfx"):
			# Metal on metal: mechs and drones are all iron.
			if kind == Kind.HERO:
				game.sfx.at("metal", t.global_position, -1.0, 0.85, 0.1)
			else:
				game.sfx.at("metal", t.global_position, -13.0, 1.2, 0.12)
	else:
		game.spawn_attack_projectile(self, t)


func _chase(delta: float) -> void:
	if not has_goal or move_goal.distance_to(Vector3(target.global_position.x, 0, target.global_position.z)) > 1.5 or repath_t <= 0:
		_set_goal(target.global_position)
	_follow_path(delta, false)


func _follow_path(delta: float, stop_at_goal: bool = true) -> void:
	repath_t -= delta
	if path_i >= path.size():
		if stop_at_goal:
			# A failed path usually means we are inside a building. Step back out and try once more.
			if _escape_building() and move_goal.distance_to(global_position) > 2.5:
				_repath()
				if path.size() > 1:
					return
			has_goal = false
		_play_idle()
		return
	var wp := path[path_i]
	var to := wp - global_position
	to.y = 0
	var step := speed_now() * delta
	if to.length() <= step:
		if not _step_on_nav(Vector3(wp.x, 0.0, wp.z)):
			_escape_building()
			_repath()
			return
		path_i += 1
		if path_i >= path.size() and stop_at_goal:
			has_goal = false
	else:
		var dir := to.normalized()
		if not _step_on_nav(global_position + dir * step):
			# The straight line to the next corner cuts through a building. Stop and go around.
			_escape_building()
			_repath()
			return
		_face(global_position + dir, delta)
	_separate(delta)
	_play_move()


func _nav_snap(p: Vector3) -> Vector3:
	var map_rid: RID = game.get_world_3d().navigation_map
	var s := NavigationServer3D.map_get_closest_point(map_rid, p)
	return Vector3(s.x, 0.0, s.z)


## Take the step only if it stays on the walkable mesh. Returns false when it would enter a building.
func _step_on_nav(dest: Vector3) -> bool:
	if game == null:
		global_position = dest
		return true
	var snapped := _nav_snap(dest)
	if Vector2(snapped.x - dest.x, snapped.z - dest.z).length() > 0.4:
		return false
	global_position = snapped
	return true


## If this unit is off the walkable mesh, put it back. Heroes also get pulled out of a closed
## pocket (on a nav island that cannot reach a lane). Returns true when it was moved.
func _escape_building() -> bool:
	if kind == Kind.STRUCTURE or game == null:
		return false
	var snapped := _nav_snap(global_position)
	var off := Vector2(snapped.x - global_position.x, snapped.z - global_position.z).length()
	if off > 0.45:
		global_position = snapped
		return true
	if kind != Kind.HERO:
		return false
	var map_rid: RID = game.get_world_3d().navigation_map
	var lane := Vector3(-92.0, 0.0, 0.0)
	var out := NavigationServer3D.map_get_path(map_rid, global_position, lane, true)
	if out.size() >= 2:
		return false
	var from := global_position
	var radii: Array[float] = [3.0, 6.0, 10.0, 16.0]
	for radius in radii:
		for i in 8:
			var a := TAU * float(i) / 8.0
			var probe := from + Vector3(cos(a), 0.0, sin(a)) * radius
			var spot := NavigationServer3D.map_get_closest_point(map_rid, probe)
			if Vector2(spot.x - probe.x, spot.z - probe.z).length() > 1.2:
				continue
			var way := NavigationServer3D.map_get_path(map_rid, spot, lane, true)
			if way.size() >= 2:
				global_position = Vector3(spot.x, 0.0, spot.z)
				if has_goal:
					_repath()
				return true
	return false


## Push away from overlapping allies so blobs spread instead of stacking.
func _separate(delta: float) -> void:
	if kind == Kind.STRUCTURE:
		return
	var push := Vector3.ZERO
	for o in game.nearby_units(global_position, radius + 2.0):
		if o == self or not o.alive or o.kind == Kind.STRUCTURE:
			continue
		if (ghosts_minions and o.kind == Kind.MINION) or (o.ghosts_minions and kind == Kind.MINION):
			continue
		var d: Vector3 = global_position - o.global_position
		d.y = 0
		var l := d.length()
		var minl: float = radius + o.radius
		if l < minl and l > 0.001:
			push += d / l * (minl - l)
	if push != Vector3.ZERO:
		var np := global_position + push * minf(1.0, delta * 6.0)
		var map_rid: RID = game.get_world_3d().navigation_map
		global_position = NavigationServer3D.map_get_closest_point(map_rid, np)
		global_position.y = 0


func _face(p: Vector3, delta: float) -> void:
	var d := p - global_position
	d.y = 0
	if d.length() < 0.01:
		return
	var want := atan2(d.x, d.z)
	facing = lerp_angle(facing, want, minf(1.0, delta * 14.0))
	if model:
		model.rotation.y = facing


# Animation hooks (heroes override).
func _play_idle() -> void:
	pass

func _play_move() -> void:
	pass

func _play_attack() -> void:
	pass


# ---------------------------------------------------------------------------------------------
# Damage / death
# ---------------------------------------------------------------------------------------------

func apply_slow(amt: float, t: float) -> void:
	slows.append({"amt": amt, "t": t})


## A decaying snare: slows by steps[0] for step_t seconds, then steps[1], and so on (e.g. 90% / 60% / 30%).
func apply_snare(steps: Array, step_t: float) -> void:
	if buffs.has("clamps"):
		return
	slows.append({"amt": float(steps[0]), "t": step_t * steps.size(), "steps": steps, "step_t": step_t, "age": 0.0})


func apply_stun(t: float) -> void:
	stun_t = maxf(stun_t, t)


## Pop the unit into the air for `t` seconds (stunned while it is up). Structures are never lifted.
func apply_knockup(t: float, height: float = 2.6) -> void:
	if kind == Kind.STRUCTURE or not alive:
		return
	if _air_t <= 0.0:
		_air_y0 = global_position.y
	_air_dur = t
	_air_t = t
	_air_h = height
	has_goal = false
	path = PackedVector3Array()
	apply_stun(t)


## Pinned to the ground: no movement, dashes or recalls, but attacks and abilities still work.
func apply_root(t: float) -> void:
	root_t = maxf(root_t, t)
	has_goal = false
	path = PackedVector3Array()
	if game and game.get("fx"):
		game.fx.telegraph(global_position, radius + 0.8, t, Color(0.75, 0.8, 0.85))


func add_shield(amount: float, t: float) -> void:
	shield = maxf(shield, amount)
	shield_t = maxf(shield_t, t)


## Returns damage actually dealt to hp.
func take_damage(amount: float, src) -> float:
	if not alive:
		return 0.0
	last_damaged_t = game.time
	if src != null and is_instance_valid(src) and src.kind == Kind.HERO:
		recent_hero_hits[src] = game.time
	if shield > 0:
		var absorbed := minf(shield, amount)
		shield -= absorbed
		amount -= absorbed
	hp -= amount
	_flash = 0.12
	if hp <= 0.0:
		hp = 0.0
		die(src)
	return amount


## Clients never decide that something dies; the host says so (net_kill).
func net_may_die() -> bool:
	var nm = game.get("net") if game != null else null
	return nm == null or not nm.is_client() or _net_die_ok


func net_kill() -> void:
	_net_die_ok = true
	die(null)
	_net_die_ok = false


## A client's copy of this unit: glide to where the host says it is and play the right clip.
func puppet_tick(delta: float) -> void:
	if not alive:
		return
	if net_pos != Vector3.INF:
		var to := net_pos - global_position
		if to.length() > 7.0:
			global_position = net_pos
		else:
			global_position = global_position.lerp(net_pos, minf(1.0, delta * 14.0))
	facing = lerp_angle(facing, net_face, minf(1.0, delta * 14.0))
	if model:
		model.rotation.y = facing
	if _net_last == Vector3.INF:
		_net_last = global_position
	_net_speed = Vector2(global_position.x - _net_last.x, global_position.z - _net_last.z).length() / maxf(delta, 0.0001)
	_net_last = global_position
	stun_t = maxf(0.0, stun_t - delta)
	_net_atk = maxf(0.0, _net_atk - delta)
	if _flash > 0:
		_flash -= delta
		_set_flash(maxf(_flash, 0.0) * 6.0)
	if _net_atk <= 0.0:
		if _net_speed > 0.8 and stun_t <= 0.0:
			_play_move()
		else:
			_play_idle()


func die(killer) -> void:
	if not net_may_die():
		return
	if not alive:
		return
	alive = false
	target = null
	game.on_unit_died(self, killer)


func _set_flash(v: float) -> void:
	for mi in _flash_meshes:
		if is_instance_valid(mi):
			mi.set_instance_shader_parameter("hit_flash", v)


func collect_flash_meshes() -> void:
	_flash_meshes.clear()
	if model:
		for mi in model.find_children("*", "MeshInstance3D", true, false):
			_flash_meshes.append(mi)
