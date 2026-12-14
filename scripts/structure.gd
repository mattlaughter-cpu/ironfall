extends "res://scripts/unit.gd"
## Towers, inhibitors (reactors) and the nexus (command core).
## Towers prioritise minions, switch to enemy heroes that hit allied heroes in range, and ramp
## damage on consecutive hits against the same hero.

const TEAM_SHADER := preload("res://shaders/team.gdshader")
const Steam = preload("res://scripts/steam.gd")
const Vic = preload("res://scripts/victorian.gd")
const DamageScript = preload("res://scripts/structure_damage.gd")

var damage

var skind := "outer"
var lane := ""
var ramp := 0
var head: Node3D
var invulnerable := false
var respawn_t := 0.0
var beam: MeshInstance3D
var range_ring: MeshInstance3D
var muzzle_point: Node3D
static var _mats := {}


func setup_structure(t: int, k: String, lane_name: String, g: Node) -> void:
	team = t
	kind = Kind.STRUCTURE
	skind = k
	lane = lane_name
	var s: Dictionary = D.STRUCTURES[k]
	max_hp = s.hp
	ad = s.ad
	armor = s.armor
	attack_range = s.range
	attack_speed = 0.83
	melee = false
	projectile_speed = 45.0
	gold_value = s.gold
	xp_value = 0
	radius = 2.2 if k != "nexus" else 4.0
	height = 7.0
	sight = 22.0
	display_name = {"outer": "Outer turret", "inner": "Inner turret", "base": "Base turret", "inhib": "Reactor", "nexus_t": "Core turret", "nexus": "Command core"}[k]
	setup(g)
	_build_model()
	ring.visible = false


func _team_mat(tex: Texture2D) -> ShaderMaterial:
	var key := "%d|%s" % [team, tex.resource_path]
	if not _mats.has(key):
		var m := ShaderMaterial.new()
		m.shader = TEAM_SHADER
		preload("res://scripts/tex.gd").detail(m)
		m.set_shader_parameter("albedo_tex", tex)
		m.set_shader_parameter("team_color", D.TEAM_COLORS[team])
		m.set_shader_parameter("glow", 2.0)
		_mats[key] = m
	return _mats[key]


func _kenney(path: String, parent: Node3D, pos: Vector3, sc: float) -> Node3D:
	var n: Node3D = load(path).instantiate()
	n.position = pos
	n.scale = Vector3.ONE * sc
	parent.add_child(n)
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		var src: Material = (mi as MeshInstance3D).mesh.surface_get_material(0)
		if src is BaseMaterial3D and src.albedo_texture:
			(mi as MeshInstance3D).material_override = _team_mat(src.albedo_texture)
	if n is MeshInstance3D:
		var src2: Material = (n as MeshInstance3D).mesh.surface_get_material(0)
		if src2 is BaseMaterial3D and src2.albedo_texture:
			(n as MeshInstance3D).material_override = _team_mat(src2.albedo_texture)
	return n


func _concrete() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.3, 0.3, 0.31)
	m.roughness = 0.85
	m.metallic = 0.2
	return m


func _box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mi.mesh = b
	mi.position = pos
	mi.material_override = mat
	parent.add_child(mi)
	return mi


func _build_model() -> void:
	model = Node3D.new()
	add_child(model)
	var col: Color = D.TEAM_COLORS[team]
	var furnace := Steam.glow(col, 2.2)
	var brass := Steam.brass(1.0)
	var copper := Steam.copper()
	var iron := Steam.iron(1.0)
	match skind:
		"inhib":
			# Pressure reactor: riveted iron plinth, copper boiler tank with a glowing team-coloured
			# sight glass, gears turning on both flanks, twin stacks venting steam.
			Steam.cyl(model, 2.5, 1.0, Vector3(0, 0.5, 0), Vic.facade(3, 0.0, 0.25), 8)
			Steam.band(model, 2.52, Vector3(0, 1.0, 0), brass, 0.14)
			Steam.cyl(model, 1.75, 3.2, Vector3(0, 2.6, 0), copper, 24)
			Steam.sphere(model, 1.75, Vector3(0, 4.2, 0), copper, 0.6)
			for y in [1.3, 2.6, 3.9]:
				Steam.band(model, 1.8, Vector3(0, y, 0), brass, 0.22)
			for k in 4:
				var a := k * TAU / 4.0 + PI * 0.25
				Steam.box(model, Vector3(0.7, 1.4, 0.18), Vector3(sin(a) * 1.72, 2.6, cos(a) * 1.72), furnace).rotation.y = a
			for side in [-1.0, 1.0]:
				Steam.gear(model, Vector3(2.0 * side, 2.4, 0), Vector3(0, 0, PI * 0.5), 1.1, brass, 14)
				Steam.chimney(model, Vector3(0.9 * side, 4.6, -0.9), 3.4, 0.32, 1.1)
			Steam.cyl(model, 0.25, 1.6, Vector3(0, 5.3, 0), brass, 10)
			Steam.sphere(model, 0.42, Vector3(0, 6.2, 0), furnace)
			radius = 2.6
			height = 7.0
		"nexus":
			# Grand engine: stepped iron foundation, brass drum, copper dome under a spinning
			# armillary around a furnace orb, four smokestacks and great flywheels.
			Steam.box(model, Vector3(10.5, 1.2, 10.5), Vector3(0, 0.6, 0), Vic.facade(3, 0.0, 0.2))
			Steam.box(model, Vector3(8.0, 1.0, 8.0), Vector3(0, 1.7, 0), Vic.facade(3, 0.0, 0.2))
			for k in 4:
				var ca := k * PI * 0.5 + PI * 0.25
				var cp := Vector3(sin(ca), 0, cos(ca)) * 6.6
				Steam.cyl(model, 0.45, 2.4, cp + Vector3(0, 1.2, 0), Vic.facade(3, 0.0, 0.2), 8)
				Steam.sphere(model, 0.4, cp + Vector3(0, 2.7, 0), Steam.glow(Color(1.0, 0.72, 0.38), 3.0))
			Steam.cyl(model, 3.3, 3.6, Vector3(0, 4.0, 0), brass, 32)
			for y in [2.6, 4.0, 5.4]:
				Steam.band(model, 3.36, Vector3(0, y, 0), copper, 0.3)
			for k in 8:
				var a := k * TAU / 8.0
				Steam.box(model, Vector3(0.9, 1.6, 0.2), Vector3(sin(a) * 3.3, 4.0, cos(a) * 3.3), furnace).rotation.y = a
			Steam.sphere(model, 3.2, Vector3(0, 5.8, 0), copper, 0.55)
			Steam.cyl(model, 0.35, 2.4, Vector3(0, 8.2, 0), brass, 10)
			var orb := Steam.sphere(model, 1.3, Vector3(0, 10.2, 0), Steam.glow(col, 4.0))
			orb.name = "Orb"
			var arm := Node3D.new()
			arm.position = Vector3(0, 10.2, 0)
			arm.name = "SpinArmillary"
			model.add_child(arm)
			Steam.band(arm, 2.1, Vector3.ZERO, brass, 0.16)
			Steam.band(arm, 2.4, Vector3.ZERO, brass, 0.14).rotation.x = PI * 0.5
			Steam.band(arm, 2.7, Vector3.ZERO, copper, 0.12).rotation.z = PI * 0.5
			for k in 4:
				var a := k * TAU / 4.0 + PI * 0.25
				Steam.chimney(model, Vector3(sin(a) * 4.3, 2.2, cos(a) * 4.3), 7.5, 0.55, 1.6)
			for side in [-1.0, 1.0]:
				Steam.gear(model, Vector3(3.9 * side, 4.0, 0), Vector3(0, 0, PI * 0.5), 2.2, brass, 20)
				Steam.gear(model, Vector3(0, 3.6, 3.9 * side), Vector3(PI * 0.5, 0, 0), 1.5, copper, 14)
			var nl := OmniLight3D.new()
			nl.light_color = col
			nl.light_energy = 4.0
			nl.omni_range = 18.0
			nl.position.y = 9.0
			model.add_child(nl)
			height = 12.0
		_:
			# Victorian rocket tower: dressed-stone plinth and shaft wrapped in brass pipes, a copper
			# boiler drum with a glowing pressure gauge, an iron gallery hung with team banners, and a
			# turning copper onion dome carrying a four-tube rocket pod.
			var big := 1.0 if skind == "outer" else 1.1
			var stone := Vic.facade(3, 0.0, 0.25)
			Steam.cyl(model, 2.15, 0.35, Vector3(0, 0.17, 0), stone, 8)
			Steam.cyl(model, 1.95, 1.2, Vector3(0, 0.9, 0), stone, 8)
			Steam.cyl(model, 1.4 * big, 3.4, Vector3(0, 3.2, 0), stone, 8, 1.22 * big)
			Steam.band(model, 1.42 * big, Vector3(0, 1.6, 0), brass, 0.18)
			for k in 4:
				var pa := k * PI * 0.5 + PI * 0.25
				var pp := Vector3(sin(pa), 0, cos(pa)) * 1.5 * big
				Steam.cyl(model, 0.13, 3.8, pp + Vector3(0, 3.1, 0), copper, 8)
				Steam.band(model, 0.17, pp + Vector3(0, 2.0, 0), brass, 0.06)
				Steam.band(model, 0.17, pp + Vector3(0, 4.2, 0), brass, 0.06)
			Steam.steam(model, Vector3(1.1, 1.3, 1.1) * big, 0.35, 0.15, Vector3(0.5, 0, 0.5))
			# Boiler drum + gauge.
			Steam.cyl(model, 1.55 * big, 1.3, Vector3(0, 5.5, 0), copper, 20)
			Steam.band(model, 1.58 * big, Vector3(0, 4.9, 0), brass, 0.18)
			Steam.band(model, 1.58 * big, Vector3(0, 6.1, 0), brass, 0.18)
			var gauge := Steam.cyl(model, 0.42, 0.08, Vector3(0, 5.5, 1.58 * big), Steam.glow(Color(1.0, 0.86, 0.6), 1.6), 20)
			gauge.rotation.x = PI * 0.5
			Steam.band(model, 0.44, Vector3(0, 5.5, 1.6 * big), brass, 0.08).rotation.x = PI * 0.5
			Steam.box(model, Vector3(0.04, 0.34, 0.03), Vector3(0.08, 5.58, 1.64 * big), iron).rotation.z = -0.5
			Steam.chimney(model, Vector3(-0.7, 6.1, -0.9) * Vector3(big, 1, big), 1.8, 0.24, 0.7)
			# Gallery + banners.
			Steam.band(model, 1.9 * big, Vector3(0, 6.25, 0), Steam.iron(), 0.1)
			Steam.cyl(model, 1.85 * big, 0.12, Vector3(0, 6.2, 0), Steam.iron(1.0), 16)
			for k in 8:
				var ga := k * TAU / 8.0
				Steam.cyl(model, 0.04, 0.6, Vector3(sin(ga) * 1.85 * big, 6.5, cos(ga) * 1.85 * big), Steam.iron(), 4)
			var cloth := StandardMaterial3D.new()
			cloth.albedo_color = col.darkened(0.35)
			cloth.roughness = 0.9
			for side in [-1.0, 1.0]:
				var bp := Vector3(side * 1.95 * big, 5.2, 0)
				var ban := Steam.box(model, Vector3(0.05, 1.8, 0.9), bp, cloth)
				ban.rotation.z = side * 0.04
				Steam.box(model, Vector3(0.06, 0.08, 1.05), bp + Vector3(0, 0.92, 0), brass)
				Steam.sphere(model, 0.16, bp + Vector3(side * 0.03, 0.0, 0), Steam.brass())
			head = Node3D.new()
			head.position.y = 6.35
			model.add_child(head)
			Steam.cyl(head, 1.15 * big, 0.3, Vector3(0, 0.15, 0), Steam.iron(1.0), 16)
			Steam.sphere(head, 1.1 * big, Vector3(0, 0.95, -0.2), copper, 1.05)
			Steam.cyl(head, 0.12, 1.0, Vector3(0, 2.4 * big, -0.2), brass, 8, 0.0)
			Steam.sphere(head, 0.2, Vector3(0, 2.05 * big, -0.2), furnace)
			# Rocket pod: iron housing with four tubes, copper rocket noses peeking out.
			Steam.box(head, Vector3(1.4, 1.1, 1.5) * big, Vector3(0, 0.95, 0.75 * big), Steam.iron(1.0))
			for tx in [-0.32, 0.32]:
				for ty in [-0.24, 0.24]:
					var tube := Steam.cyl(head, 0.2 * big, 0.5, Vector3(tx * big, 0.95 + ty * big, 1.6 * big), brass, 10)
					tube.rotation.x = PI * 0.5
					var nose := Steam.cyl(head, 0.13 * big, 0.25, Vector3(tx * big, 0.95 + ty * big, 1.72 * big), copper, 8, 0.0)
					nose.rotation.x = PI * 0.5
			Steam.box(head, Vector3(1.5, 0.12, 0.2) * big, Vector3(0, 1.55 * big, 1.5 * big), brass)
			muzzle_point = Node3D.new()
			muzzle_point.position = Vector3(0, 0.95, 2.0 * big)
			head.add_child(muzzle_point)
			var light := OmniLight3D.new()
			light.light_color = col
			light.light_energy = 1.6
			light.omni_range = 9.0
			light.position = Vector3(0, 2.0, 2.2)
			model.add_child(light)
			# Range ring (shown when the player is near).
			range_ring = MeshInstance3D.new()
			var q := QuadMesh.new()
			q.orientation = PlaneMesh.FACE_Y
			q.size = Vector2((attack_range + radius) * 2.0, (attack_range + radius) * 2.0)
			range_ring.mesh = q
			var rm := ShaderMaterial.new()
			rm.shader = RING_SHADER
			rm.set_shader_parameter("color", Color(col.r, col.g, col.b, 0.5))
			rm.set_shader_parameter("thickness", 0.02)
			rm.set_shader_parameter("dash", 48.0)
			range_ring.material_override = rm
			range_ring.position.y = 0.15
			range_ring.visible = false
			add_child(range_ring)
			# Beam drawn on shot.
			beam = MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(0.25, 0.25, 1.0)
			beam.mesh = bm
			var bmat := StandardMaterial3D.new()
			bmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			bmat.albedo_color = col.lerp(Color(1.0, 0.7, 0.35), 0.5)
			bmat.emission_enabled = true
			bmat.emission = col.lerp(Color(1.0, 0.6, 0.25), 0.5)
			bmat.emission_energy_multiplier = 6.0
			beam.material_override = bmat
			beam.visible = false
			beam.top_level = true
			add_child(beam)
	collect_flash_meshes()
	damage = DamageScript.new(self)


func is_turret() -> bool:
	return skind in ["outer", "inner", "base", "nexus_t"]


## League rule: a structure can't be damaged until the one in front of it (same lane) falls.
func targetable() -> bool:
	return alive and not invulnerable


func tick(delta: float) -> void:
	if not alive:
		if skind == "inhib":
			respawn_t -= delta
			if respawn_t <= 0.0:
				game.respawn_inhib(self)
		return
	_tick_status(delta)
	if damage:
		damage.tick(delta)
	for c in model.get_children():
		if c.name.begins_with("Spin"):
			(c as Node3D).rotate_object_local(Vector3.UP, delta * (1.6 if c.name.begins_with("SpinGear") else 0.5))
	if not is_turret():
		return
	attack_cd = maxf(0.0, attack_cd - delta)
	_pick_target()
	if target != null:
		var tp: Vector3 = target.global_position
		var d := Vector3(tp.x, head.global_position.y, tp.z) - head.global_position
		if d.length() > 0.1:
			head.rotation.y = lerp_angle(head.rotation.y, atan2(d.x, d.z), minf(1.0, delta * 8.0))
		if attack_cd <= 0.0:
			attack_cd = 1.0 / attack_speed
			_fire(target)
	if beam.visible:
		beam.set_meta("t", beam.get_meta("t", 0.0) - delta)
		if beam.get_meta("t") <= 0.0:
			beam.visible = false
	if range_ring:
		var p = game.player
		range_ring.visible = p != null and p.alive and p.team != team and dist_to(p) < attack_range + 12.0


## Client puppet: gears turn, damage effects play, the head follows whatever the host says it is shooting.
func puppet_tick(delta: float) -> void:
	if not alive:
		return
	if damage:
		damage.tick(delta)
	for c in model.get_children():
		if c.name.begins_with("Spin"):
			(c as Node3D).rotate_object_local(Vector3.UP, delta * (1.6 if c.name.begins_with("SpinGear") else 0.5))
	if not is_turret():
		return
	if target != null and (not is_instance_valid(target) or not target.alive):
		target = null
	if target != null and head:
		var tp: Vector3 = target.global_position
		var d := Vector3(tp.x, head.global_position.y, tp.z) - head.global_position
		if d.length() > 0.1:
			head.rotation.y = lerp_angle(head.rotation.y, atan2(d.x, d.z), minf(1.0, delta * 8.0))
	if beam.visible:
		beam.set_meta("t", beam.get_meta("t", 0.0) - delta)
		if beam.get_meta("t") <= 0.0:
			beam.visible = false
	if range_ring:
		var p = game.player
		range_ring.visible = p != null and p.alive and p.team != team and dist_to(p) < attack_range + 12.0


func _pick_target() -> void:
	var cur = target
	if cur != null and (not is_instance_valid(cur) or not cur.alive or not cur.visible_to[team] or edge_dist(cur) > attack_range):
		cur = null
		ramp = 0
	# Switch to a hero that just hit an allied hero inside our range.
	for o in game.nearby_units(global_position, attack_range + 6.0):
		if o.kind == Kind.HERO and is_enemy(o) and o.visible_to[team] and edge_dist(o) <= attack_range:
			if game.time - o.get_meta("hit_ally_hero_t", -100.0) < 1.5 and o.get_meta("hit_ally_hero_team", -1) == team:
				if cur != o:
					ramp = 0
				target = o
				return
	if cur != null:
		target = cur
		return
	var best = null
	var best_score := INF
	for o in game.nearby_units(global_position, attack_range + 6.0):
		if not is_enemy(o) or not o.visible_to[team] or edge_dist(o) > attack_range:
			continue
		if o.kind == Kind.STRUCTURE or o.kind == Kind.CAMP:
			continue
		var pri := 0.0 if o.kind == Kind.MINION else 1.0
		var score := pri * 1000.0 + edge_dist(o)
		if score < best_score:
			best_score = score
			best = o
	if best != target:
		ramp = 0
	target = best


func _fire(t) -> void:
	var dmg := ad
	if game.net.is_host():
		game.net.ev("fire", [net_id, t.net_id])
	if t.kind == Kind.HERO:
		dmg *= 1.0 + 0.4 * ramp
		ramp = mini(ramp + 1, 4)
	elif t.kind == Kind.MINION:
		dmg = t.max_hp * (0.45 if t.mtype == "melee" else 0.7 if t.mtype == "ranged" else 0.14)
	var from := muzzle_point.global_position if muzzle_point else head.global_position + Vector3(0, 0.4, 0)
	var to: Vector3 = t.global_position + Vector3(0, t.height * 0.5, 0)
	var launch := (to - from).normalized()
	if muzzle_point and head:
		launch = (muzzle_point.global_position - head.global_position).normalized()
	game.spawn_tower_rocket(self, t, dmg, from, launch)
	game.fx.muzzle(from, Color(1.0, 0.7, 0.35))
	if game.get("sfx"):
		game.sfx.at("rocket", from, 0.0, 0.75)
		game.sfx.at("cannon", from, -6.0, 0.8)
	# Recoil: kick the barrel head back a touch.
	if head:
		var tw := head.create_tween()
		tw.tween_property(head, "scale", Vector3(1.0, 1.0, 0.9), 0.05)
		tw.tween_property(head, "scale", Vector3.ONE, 0.2)


func take_damage(amount: float, src) -> float:
	if invulnerable:
		return 0.0
	# Backdoor protection: heroes deal reduced damage to structures with no minions nearby.
	if src != null and is_instance_valid(src) and src.kind == Kind.HERO and skind != "inhib" and skind != "nexus":
		var minions_near := false
		for o in game.nearby_units(global_position, 18.0):
			if o.kind == Kind.MINION and o.team == src.team:
				minions_near = true
				break
		if not minions_near:
			amount *= 0.4
	var dealt: float = super.take_damage(amount, src)
	if damage and dealt > 0.0:
		damage.on_hit()
		damage.update()
	return dealt


func die(killer) -> void:
	if not alive or not net_may_die():
		return
	super.die(killer)
	game.fx.explosion(global_position + Vector3(0, 3, 0), 5.0, Color(1.0, 0.6, 0.2))
	game.fx.make_fire_at(global_position + Vector3(0, 1, 0))
	game.shake(0.8)
	if game.get("sfx"):
		game.sfx.at("clang", global_position, 0.0, 0.5)
		game.sfx.at("steam", global_position, 0.0, 0.6)
	if skind == "inhib":
		respawn_t = D.INHIB_RESPAWN
		model.scale = Vector3(1, 0.3, 1)
	else:
		model.visible = false
		if range_ring:
			range_ring.visible = false
		# Leave a wrecked boiler: split plinth, a toppled drum and a ruptured pipe venting steam.
		var wreck := Node3D.new()
		add_child(wreck)
		Steam.cyl(wreck, 2.3, 1.0, Vector3(0, 0.5, 0), Steam.iron(1.0), 8).rotation = Vector3(0.08, 0.3, -0.06)
		var drum := Steam.cyl(wreck, 1.3, 2.6, Vector3(1.2, 1.4, 0.4), Steam.brass(1.0), 18)
		drum.rotation = Vector3(0.3, 0.5, 1.35)
		Steam.band(wreck, 1.33, Vector3(1.2, 1.4, 0.4), Steam.copper(), 0.2).rotation = drum.rotation
		Steam.steam(wreck, Vector3(-0.4, 1.2, -0.3), 0.9, 0.4, Vector3(0.6, 0.0, 0.3))
