extends Node3D
## World-side logic and visuals for Deadeye's and Hound's abilities: the Longshot charge and
## shot, oil slicks that topple whoever walks in, Phase Anchor beacons with their tether, the
## Voltaic Barrier shell and its shocks, the Seeker Hook chain and pull, Signal Jammer bursts and
## the Breach Charge. Runs on game time (Engine.time_scale), like everything else.

const D = preload("res://scripts/data.gd")
const Unit = preload("res://scripts/unit.gd")
const VOLT_SHADER := preload("res://shaders/voltaic.gdshader")

var game: Node
var _sights: Array = []     # Longshot charges
var _slicks: Array = []     # oil patches
var _tethers: Array = []    # {a, b, node, until}
var _shells := {}           # hero -> shell node
var _beam_mesh: BoxMesh


func _ready() -> void:
	_beam_mesh = BoxMesh.new()
	_beam_mesh.size = Vector3(1, 1, 1)


func _snd(group: String, pos: Vector3, vol: float = 0.0, pitch: float = 1.0) -> void:
	if game.get("sfx"):
		game.sfx.at(group, pos, vol, pitch)


func _glow_mat(col: Color, energy: float, alpha: float = 1.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(col.r, col.g, col.b, alpha).lightened(0.4)
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = energy
	if alpha < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return m


## A stretched box between two points (laser sights, tracers, chains, tethers).
func _line(from: Vector3, to: Vector3, width: float, mat: Material, node: MeshInstance3D = null) -> MeshInstance3D:
	if node == null:
		node = MeshInstance3D.new()
		node.mesh = _beam_mesh
		node.material_override = mat
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
	node.global_position = (from + to) * 0.5
	if from.distance_squared_to(to) > 1e-4:
		var dn := (to - from).normalized()
		node.look_at(to, Vector3.UP if absf(dn.y) < 0.98 else Vector3.RIGHT)
	node.scale = Vector3(width, width, maxf(from.distance_to(to), 0.01))
	return node


func _fade_free(n: Node3D, mat: StandardMaterial3D, t: float) -> void:
	var tw := n.create_tween()
	tw.tween_property(mat, "albedo_color:a", 0.0, t)
	tw.parallel().tween_property(mat, "emission_energy_multiplier", 0.0, t)
	tw.tween_callback(n.queue_free)


# ============================================================================================
# Longshot
# ============================================================================================

func snipe(hero, dir: Vector3, rng: float, width: float, dmg: float, charge: float, dist_bonus: float) -> void:
	hero.stop()
	hero.channel_t = charge
	hero.facing = atan2(dir.x, dir.z)
	if hero.model:
		hero.model.rotation.y = hero.facing
	if hero.rig:
		hero.rig.shoulder(charge + 0.8)
	var col: Color = Color(1.0, 0.15, 0.08)
	var mat := _glow_mat(col, 8.0, 0.9)
	var sight := _line(hero.global_position, hero.global_position + dir, 0.06, mat)
	var dot := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.35
	sm.height = 0.7
	dot.mesh = sm
	dot.material_override = _glow_mat(col, 8.0, 0.9)
	add_child(dot)
	_sights.append({"hero": hero, "dir": dir, "rng": rng, "width": width, "dmg": dmg, "charge": charge, "bonus": dist_bonus, "t": 0.0, "node": sight, "mat": mat, "dot": dot})
	_snd("field", hero.global_position, -4.0, 1.7)
	_snd("latch", hero.global_position, -6.0, 1.3)


func _muzzle(hero) -> Vector3:
	return hero.rig.muzzle_pos() if hero.rig else hero.global_position + Vector3(0, hero.height * 0.6, 0)


## First enemy (not a building) along the line, or null. Returns [unit, distance].
func _first_on_line(hero, from: Vector3, dir: Vector3, rng: float, width: float) -> Array:
	var best = null
	var best_s := rng
	var flat := Vector3(from.x, 0, from.z)
	var step := 8.0
	var seen := {}
	var s0 := 0.0
	while s0 <= rng:
		for o in game.nearby_units(flat + dir * s0, step + width + 2.0):
			if seen.has(o):
				continue
			seen[o] = true
			if not hero.is_enemy(o) or not o.alive or not o.targetable() or o.kind == Unit.Kind.STRUCTURE:
				continue
			var rel: Vector3 = o.global_position - flat
			rel.y = 0
			var s := rel.dot(dir)
			if s < 0.0 or s > best_s:
				continue
			if (rel - dir * s).length() <= width + o.radius:
				best = o
				best_s = s
		s0 += step
	return [best, best_s]


func _tick_sights(delta: float) -> void:
	for i in range(_sights.size() - 1, -1, -1):
		var e: Dictionary = _sights[i]
		var h = e.hero
		e.t += delta
		var broken: bool = not is_instance_valid(h) or not h.alive or h.is_stunned() or h.silence_t > 0.0
		if broken:
			_end_sight(e)
			_sights.remove_at(i)
			continue
		var from := _muzzle(h)
		var hit: Array = _first_on_line(h, from, e.dir, e.rng, e.width)
		var end: Vector3 = Vector3(from.x, 0, from.z) + e.dir * float(hit[1])
		end.y = from.y * 0.6 if hit[0] == null else hit[0].global_position.y + hit[0].height * 0.55
		_line(from, end, 0.05 + 0.04 * (e.t / e.charge), e.mat, e.node)
		e.mat.albedo_color.a = 0.45 + 0.45 * (e.t / e.charge) * (0.7 + 0.3 * sin(e.t * 60.0))
		(e.dot as Node3D).global_position = end
		if e.t >= e.charge:
			_fire_snipe(e, from, hit)
			_end_sight(e)
			_sights.remove_at(i)


func _end_sight(e: Dictionary) -> void:
	for k in ["node", "dot"]:
		if is_instance_valid(e[k]):
			(e[k] as Node).queue_free()


func _fire_snipe(e: Dictionary, from: Vector3, hit: Array) -> void:
	var h = e.hero
	var o = hit[0]
	var dist: float = hit[1]
	var end: Vector3 = Vector3(from.x, 0, from.z) + e.dir * dist
	end.y = from.y * 0.6 if o == null else o.global_position.y + o.height * 0.55
	var col: Color = Color(1.0, 0.85, 0.55).lerp(D.TEAM_COLORS[h.team], 0.3)
	# Tracer: bright core plus a soft wide glow that fades fast.
	var core := _glow_mat(Color(1, 0.97, 0.9), 12.0, 1.0)
	_fade_free(_line(from, end, 0.12, core), core, 0.22)
	var halo := _glow_mat(col, 4.0, 0.5)
	_fade_free(_line(from, end, 0.55, halo), halo, 0.45)
	game.fx.muzzle(from, col)
	if h.rig:
		h.rig.kick()
	_snd("cannon", from, 1.0, 1.55)
	_snd("rifle", from, -2.0, 0.8)
	if h == game.player:
		game.shake(0.25)
	if o != null:
		var amount: float = e.dmg * (1.0 + e.bonus * clampf(dist / e.rng, 0.0, 1.0))
		game.deal_damage(h, o, amount, Unit.DmgType.PHYSICAL, true)
		game.fx.explosion(end, 1.3, col)
		game.fx.float_text(end + Vector3(0, 1.5, 0), "%d" % int(amount), Color(1.0, 0.8, 0.35), 72)
		_snd("clang", end, 0.0, 1.3)


# ============================================================================================
# Oil Slick
# ============================================================================================

func oil(hero, pos: Vector3, radius: float, dur: float, stun: float, slow: float, burn: float = 0.0) -> void:
	# Canister lobbed in an arc, then the slick spreads.
	var can := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.22
	cm.bottom_radius = 0.22
	cm.height = 0.5
	can.mesh = cm
	can.material_override = preload("res://scripts/steam.gd").brass(0.0)
	add_child(can)
	var from: Vector3 = _muzzle(hero)
	can.global_position = from
	var flight := clampf(from.distance_to(pos) / 30.0, 0.25, 0.6)
	var tw := can.create_tween()
	tw.tween_method(func(k: float):
		if is_instance_valid(can):
			can.global_position = from.lerp(pos, k) + Vector3(0, sin(k * PI) * 5.0, 0)
			can.rotation = Vector3(k * 9.0, k * 5.0, 0)
	, 0.0, 1.0, flight)
	tw.tween_callback(func():
		can.queue_free()
		_spawn_slick(hero, pos, radius, dur, stun, slow, burn))
	_snd("latch", from, -6.0, 0.8)


func _spawn_slick(hero, pos: Vector3, radius: float, dur: float, stun: float, slow: float, burn: float) -> void:
	var root := Node3D.new()
	add_child(root)
	root.global_position = Vector3(pos.x, 0.22, pos.z)
	var oil_mat := StandardMaterial3D.new()
	oil_mat.albedo_color = Color(0.12, 0.09, 0.05, 0.95)
	oil_mat.metallic = 0.7
	oil_mat.roughness = 0.18
	oil_mat.emission_enabled = true
	oil_mat.emission = Color(0.25, 0.14, 0.04)
	oil_mat.emission_energy_multiplier = 0.8
	oil_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	oil_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	# A disc, not a square plane. Thin cylinder reads as a circle from the camera.
	var mi := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = radius
	disc.bottom_radius = radius
	disc.height = 0.05
	disc.radial_segments = 40
	mi.mesh = disc
	mi.material_override = oil_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	var rim_mat := StandardMaterial3D.new()
	rim_mat.albedo_color = Color(0.85, 0.55, 0.15)
	rim_mat.emission_enabled = true
	rim_mat.emission = Color(1.0, 0.62, 0.15)
	rim_mat.emission_energy_multiplier = 3.0
	rim_mat.metallic = 0.8
	rim_mat.roughness = 0.25
	for i in 32:
		var stud := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.22
		sm.height = 0.28
		stud.mesh = sm
		stud.material_override = rim_mat
		stud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var ang := TAU * float(i) / 32.0
		stud.position = Vector3(cos(ang) * radius, 0.12, sin(ang) * radius)
		root.add_child(stud)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(pos)
	for k in 5:
		var blob := MeshInstance3D.new()
		var sm := SphereMesh.new()
		var rr := rng.randf_range(0.25, 0.55)
		sm.radius = rr
		sm.height = rr * 0.2
		blob.mesh = sm
		blob.material_override = oil_mat
		blob.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var a := rng.randf() * TAU
		var d := rng.randf_range(0.0, radius * 0.62)
		blob.position = Vector3(cos(a) * d, 0.02, sin(a) * d)
		root.add_child(blob)
	root.scale = Vector3.ONE * 0.15
	var tw := root.create_tween()
	tw.tween_property(root, "scale", Vector3.ONE, 0.35).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	_slicks.append({"pos": Vector3(pos.x, 0, pos.z), "r": radius, "t": dur, "team": hero.team, "owner": hero, "stun": stun, "slow": slow, "dmg": burn, "slipped": {}, "node": root})
	_snd("slime", pos, 0.0, 0.8)
	game.fx.telegraph(pos, radius, 0.4, Color(0.3, 0.25, 0.15))


func _immune_to_slip(o) -> bool:
	if o.get("buffs") != null and o.buffs.has("clamps"):
		return true
	# Hover platforms float over the slick.
	if o.kind == Unit.Kind.HERO and o.spec.get("chassis", "") == "gyro":
		return true
	return false


func _tick_slicks(delta: float) -> void:
	for i in range(_slicks.size() - 1, -1, -1):
		var e: Dictionary = _slicks[i]
		e.t -= delta
		if e.t <= 0.0:
			var n: Node3D = e.node
			var tw := n.create_tween()
			tw.tween_property(n, "scale", Vector3.ONE * 0.01, 0.6)
			tw.tween_callback(n.queue_free)
			_slicks.remove_at(i)
			continue
		for o in game.nearby_units(e.pos, e.r + 3.0):
			if e.slipped.has(o) or o.team == e.team or not o.alive or not o.targetable():
				continue
			if o.kind == Unit.Kind.STRUCTURE:
				continue
			var d := Vector2(o.global_position.x - e.pos.x, o.global_position.z - e.pos.z).length()
			if d > e.r * 0.92:
				continue
			e.slipped[o] = true
			var burn: float = float(e.get("dmg", 0.0))
			if burn > 0.0 and is_instance_valid(e.owner):
				# Drones take more, so a ranked slick helps clear a wave without deleting heroes.
				var amount := burn * (1.75 if o.kind == Unit.Kind.MINION else 1.0)
				game.deal_damage(e.owner, o, amount, Unit.DmgType.MAGIC, true)
			if _immune_to_slip(o):
				continue
			_slip(o, float(e.stun), float(e.slow))


func _slip(o, stun: float, slow: float) -> void:
	o.apply_stun(stun)
	o.apply_slow(slow, stun + 1.2)
	game.fx.float_text(o.global_position + Vector3(0, o.height + 0.5, 0), "SLIPPED!", Color(0.95, 0.85, 0.5), 50)
	_snd("slime", o.global_position, -2.0, 1.2)
	_snd("clang", o.global_position, -6.0, 0.6)
	var m: Node3D = o.get("model")
	if m == null or not is_instance_valid(m):
		return
	# Feet go out from under them: fall flat on the back, lie there, scramble up.
	var tilt := -1.35
	if o.kind == Unit.Kind.HERO and o.get("chassis") != null:
		tilt = -0.35   # a crawler only skids
	var base_y := m.position.y
	var tw := m.create_tween()
	tw.tween_property(m, "rotation:x", tilt, 0.16).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tw.parallel().tween_property(m, "position:y", base_y + 0.35, 0.16)
	tw.tween_interval(maxf(0.05, stun - 0.45))
	tw.tween_property(m, "rotation:x", 0.0, 0.3).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	tw.parallel().tween_property(m, "position:y", base_y, 0.3)


# ============================================================================================
# Phase Anchor
# ============================================================================================

func anchor_beacon(hero, pos: Vector3, window: float) -> Node3D:
	var col: Color = D.TEAM_COLORS[hero.team].lightened(0.35)
	var b := Node3D.new()
	add_child(b)
	b.global_position = Vector3(pos.x, 0.05, pos.z)
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 1.05
	tm.outer_radius = 1.3
	ring.mesh = tm
	ring.material_override = _glow_mat(col, 4.0, 0.9)
	ring.scale = Vector3(1, 0.25, 1)
	b.add_child(ring)
	var col_m := MeshInstance3D.new()
	var cy := CylinderMesh.new()
	cy.top_radius = 0.05
	cy.bottom_radius = 0.32
	cy.height = 7.0
	col_m.mesh = cy
	col_m.material_override = _glow_mat(col, 3.0, 0.35)
	col_m.position.y = 3.5
	b.add_child(col_m)
	var core := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.35
	sm.height = 0.7
	core.mesh = sm
	core.material_override = _glow_mat(Color(1, 1, 1).lerp(col, 0.5), 6.0)
	core.position.y = 1.2
	b.add_child(core)
	var l := OmniLight3D.new()
	l.light_color = col
	l.light_energy = 2.5
	l.omni_range = 6.0
	l.position.y = 1.5
	b.add_child(l)
	# The ring shrinks as the window runs out.
	var tw := b.create_tween()
	tw.tween_property(ring, "scale", Vector3(0.25, 0.25, 0.25), window)
	var tw2 := b.create_tween().set_loops()
	tw2.tween_property(core, "position:y", 1.6, 0.4).set_trans(Tween.TRANS_SINE)
	tw2.tween_property(core, "position:y", 1.2, 0.4).set_trans(Tween.TRANS_SINE)
	_tethers.append({"a": hero, "b": core, "node": null, "mat": _glow_mat(col, 2.5, 0.45), "width": 0.07})
	_snd("field", pos, -3.0, 1.3)
	return b


# ============================================================================================
# Voltaic Barrier
# ============================================================================================

func voltaic_shell(hero, dur: float) -> void:
	if _shells.has(hero) and is_instance_valid(_shells[hero]):
		(_shells[hero] as Node).queue_free()
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 2.6
	sm.height = 5.6
	mi.mesh = sm
	var mat := ShaderMaterial.new()
	mat.shader = VOLT_SHADER
	mat.set_shader_parameter("tint", D.TEAM_COLORS[hero.team].lerp(Color(0.5, 0.85, 1.0), 0.6))
	mat.set_shader_parameter("strength", 0.0)
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position.y = 2.3
	hero.add_child(mi)
	_shells[hero] = mi
	var tw := mi.create_tween()
	tw.tween_property(mat, "shader_parameter/strength", 1.0, 0.2)
	tw.tween_interval(maxf(0.1, dur - 0.5))
	tw.tween_property(mat, "shader_parameter/strength", 0.0, 0.3)
	tw.tween_callback(func():
		_shells.erase(hero)
		mi.queue_free())
	_snd("field", hero.global_position, 0.0, 0.7)
	_snd("arc", hero.global_position, -4.0, 1.2)


func strip_shell(hero) -> void:
	if _shells.has(hero) and is_instance_valid(_shells[hero]):
		(_shells[hero] as Node).queue_free()
	_shells.erase(hero)


## Jagged lightning from the barrier to whoever hit it.
func zap(hero, src) -> void:
	var a: Vector3 = hero.global_position + Vector3(0, hero.height * 0.55, 0)
	var b: Vector3 = src.global_position + Vector3(0, src.height * 0.55, 0)
	var col := Color(0.6, 0.9, 1.0)
	var pts: Array = [a]
	for k in range(1, 5):
		var p: Vector3 = a.lerp(b, k / 5.0)
		pts.append(p + Vector3(randf_range(-0.6, 0.6), randf_range(-0.5, 0.5), randf_range(-0.6, 0.6)))
	pts.append(b)
	var mat := _glow_mat(col, 9.0, 1.0)
	for k in range(pts.size() - 1):
		_fade_free(_line(pts[k], pts[k + 1], 0.09, mat), mat, 0.16)
	game.fx.melee_hit(b, col)
	_snd("zap", b, -3.0, 1.1)


# ============================================================================================
# Seeker Hook
# ============================================================================================

func hook(hero, dir: Vector3, rng: float, width: float, speed: float, dmg: float, stun: float) -> void:
	var p = game.spawn_skillshot(hero, dir, rng, width, speed, dmg, false, 0.0, Unit.DmgType.PHYSICAL)
	if p == null:
		return
	p.ignore_structures = true
	var chain_mat := _glow_mat(Color(1.0, 0.65, 0.25), 6.0, 0.95)
	_tethers.append({"a": hero, "b": p, "node": null, "mat": chain_mat, "width": 0.3})
	p.on_hit = func(o):
		if o.kind == Unit.Kind.STRUCTURE or not is_instance_valid(hero) or not hero.alive:
			return
		_pull(hero, o, stun, chain_mat)
	_snd("harpoon", hero.global_position, 0.0, 0.8)


func _pull(hero, o, stun: float, chain_mat: Material) -> void:
	var hp: Vector3 = hero.global_position
	var away: Vector3 = o.global_position - hp
	away.y = 0
	var dest: Vector3 = hp + away.normalized() * (hero.radius + o.radius + 0.8)
	_tethers.append({"a": hero, "b": o, "node": null, "mat": chain_mat, "width": 0.12, "until": game.time + 0.4})
	_snd("latch", o.global_position, 0.0, 0.7)
	_snd("clang", o.global_position, -3.0, 0.8)
	if o.kind == Unit.Kind.HERO:
		o.cancel_recall()
		o.channel_t = 0.0
		o.start_dash(dest, 0.32, 1.2, func(t): t.apply_stun(stun))
	else:
		var tw: Tween = o.create_tween()
		tw.tween_property(o, "global_position", dest, 0.32).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.tween_callback(func(): if is_instance_valid(o): o.apply_stun(stun))


# ============================================================================================
# Signal Jammer
# ============================================================================================

func jammer(hero, pos: Vector3, radius: float, silence: float, dmg: float) -> void:
	var col := Color(0.75, 0.4, 1.0)
	game.fx.shockwave(pos, radius, col)
	game.fx.telegraph(pos, radius, 0.5, col)
	var dome := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = radius
	sm.height = radius
	dome.mesh = sm
	var dm := _glow_mat(col, 1.6, 0.28)
	dome.material_override = dm
	add_child(dome)
	dome.global_position = Vector3(pos.x, 0, pos.z)
	dome.scale = Vector3(0.2, 0.2, 0.2)
	var tw := dome.create_tween()
	tw.tween_property(dome, "scale", Vector3.ONE, 0.18)
	_fade_free(dome, dm, 0.6)
	for o in game.nearby_units(pos, radius + 3.0):
		if not hero.is_enemy(o) or not o.alive or not o.targetable() or o.kind == Unit.Kind.STRUCTURE:
			continue
		if Vector2(o.global_position.x - pos.x, o.global_position.z - pos.z).length() > radius + o.radius:
			continue
		game.deal_damage(hero, o, dmg, Unit.DmgType.MAGIC, true)
		if o.kind == Unit.Kind.HERO:
			o.silence(silence)
		else:
			o.silence_t = maxf(o.silence_t, silence)
		game.fx.float_text(o.global_position + Vector3(0, o.height + 0.6, 0), "JAMMED", col.lightened(0.3), 46)
	_snd("glitch", pos, 0.0, 0.9)
	_snd("zap", pos, -6.0, 0.6)


# ============================================================================================
# Breach Charge
# ============================================================================================

func breach(hero, t, dmg: float, stun: float, strip_bonus: float, insulate: float) -> void:
	var to_t: Vector3 = t.global_position - hero.global_position
	to_t.y = 0
	var dest: Vector3 = t.global_position - to_t.normalized() * (t.radius + hero.radius + 0.2)
	hero.buffs["insulated"] = {"t": insulate}
	game.fx.haste(hero, insulate, Color(0.9, 0.55, 0.25))
	_snd("steam", hero.global_position, -2.0, 0.8)
	var on_end := func(h):
		if not is_instance_valid(t) or not t.alive:
			return
		var stripped: float = t.shield
		t.shield = 0.0
		var had_barrier: bool = t.buffs.has("voltaic")
		for k in ["voltaic", "haste", "clamps"]:
			if t.buffs.has(k):
				t.buffs.erase(k)
				t._on_buff_end(k)
		strip_shell(t)
		var total: float = dmg + stripped * strip_bonus
		if had_barrier:
			total *= 1.25
		game.deal_damage(h, t, total, Unit.DmgType.PHYSICAL, true)
		t.apply_stun(stun)
		game.fx.explosion(t.global_position + Vector3(0, 1.5, 0), 2.4, Color(1.0, 0.6, 0.3))
		game.fx.shockwave(t.global_position, 4.0, Color(1.0, 0.6, 0.3))
		if stripped > 0.0 or had_barrier:
			game.fx.float_text(t.global_position + Vector3(0, t.height + 0.8, 0), "BREACHED", Color(1.0, 0.6, 0.3), 60)
		_snd("chop", t.global_position, 0.0, 0.7)
		_snd("arc", t.global_position, -4.0, 0.6)
		if h == game.player:
			game.shake(0.35)
	hero.start_dash(dest, 0.3, 3.0, on_end)


# ============================================================================================
# Tick
# ============================================================================================

func _process(delta: float) -> void:
	if game == null:
		return
	_tick_sights(delta)
	_tick_slicks(delta)
	for i in range(_tethers.size() - 1, -1, -1):
		var e: Dictionary = _tethers[i]
		var dead: bool = not is_instance_valid(e.a) or not is_instance_valid(e.b) or (e.has("until") and game.time > e.until)
		if not dead and e.a.get("alive") == false:
			dead = true
		if not dead and e.b is Node3D and e.b.get("alive") == false:
			dead = true
		if dead:
			if e.node and is_instance_valid(e.node):
				(e.node as Node).queue_free()
			_tethers.remove_at(i)
			continue
		var a: Vector3 = e.a.global_position + Vector3(0, e.a.height * 0.55, 0)
		var bn: Node3D = e.b
		var b: Vector3 = bn.global_position + (Vector3(0, bn.height * 0.55, 0) if bn.get("height") != null else Vector3.ZERO)
		e.node = _line(a, b, e.width, e.mat, e.node)
