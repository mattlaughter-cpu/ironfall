extends Node3D
## Vision wards: clockwork "watch-lanterns". Each hero carries charges that recharge over time.
## A ward reveals a radius for its team and lights the ground around it. Enemy wards are hidden
## from the player unless an allied unit stands next to one (they can then be smashed with F/RMB).

const Steam = preload("res://scripts/steam.gd")
const D = preload("res://scripts/data.gd")

const SIGHT := 15.0
const LIFETIME := 150.0
const MAX_CHARGES := 2
const RECHARGE := 80.0
const PLACE_RANGE := 9.0
const REVEAL_RANGE := 5.0

var game: Node
var wards: Array = []          # {team, pos(Vector2), t, node, light, cap, owner}
var charges := {}              # hero -> {n, t}


func setup(g: Node) -> void:
	game = g


func charges_of(hero) -> Dictionary:
	if not charges.has(hero):
		charges[hero] = {"n": MAX_CHARGES, "t": RECHARGE}
	return charges[hero]


func can_place(hero) -> bool:
	return hero.alive and charges_of(hero).n > 0


## Place a ward for hero at (or toward) point. Returns true if placed.
func place(hero, point: Vector3) -> bool:
	if not can_place(hero):
		return false
	var hp: Vector3 = hero.global_position
	var d := Vector3(point.x - hp.x, 0, point.z - hp.z)
	if d.length() > PLACE_RANGE:
		d = d.normalized() * PLACE_RANGE
	var p := hp + d
	var nav := NavigationServer3D.map_get_closest_point(game.get_world_3d().navigation_map, p)
	p = Vector3(nav.x, 0, nav.z)
	var c := charges_of(hero)
	c.n -= 1
	# Oldest ward of this hero goes if they already have 3 out.
	var mine := wards.filter(func(w): return w.owner == hero)
	if mine.size() >= 3:
		_remove(mine[0])
	wards.append(_build(hero.team, p, hero))
	return true


## Position (x, z as a Vector2) of the hero's team ward nearest the cursor, within `pick` metres of it.
func warp_target(hero, point: Vector3, pick: float):
	var best = null
	var bd := pick
	for w in wards:
		if int(w.team) != int(hero.team):
			continue
		var d := Vector2(w.pos.x - point.x, w.pos.y - point.z).length()
		if d <= bd:
			bd = d
			best = w.pos
	return best


func _build(team: int, p: Vector3, owner) -> Dictionary:
	var col: Color = D.TEAM_COLORS[team]
	var root := Node3D.new()
	root.position = p
	add_child(root)
	# Tripod legs, a brass clockwork body with a spinning gear, a glass lantern with a team flame,
	# and a little iron cap.
	for k in 3:
		var a := TAU * k / 3.0
		var leg := Steam.cyl(root, 0.06, 1.5, Vector3(cos(a) * 0.35, 0.7, sin(a) * 0.35), Steam.iron(), 6)
		leg.rotation = Vector3(sin(a) * 0.35, 0, -cos(a) * 0.35)
	Steam.cyl(root, 0.32, 0.4, Vector3(0, 1.45, 0), Steam.brass(1.0), 10)
	var gear := Steam.gear(root, Vector3(0, 1.45, 0.34), Vector3(PI * 0.5, 0, 0), 0.24, Steam.copper(), 8)
	Steam.cyl(root, 0.22, 0.55, Vector3(0, 1.95, 0), Steam.glow(col.lerp(Color(1, 0.8, 0.5), 0.35), 4.0), 8)
	for k in 4:
		var a := TAU * k / 4.0
		Steam.box(root, Vector3(0.04, 0.6, 0.04), Vector3(cos(a) * 0.23, 1.95, sin(a) * 0.23), Steam.brass())
	var cap := Steam.cyl(root, 0.05, 0.3, Vector3(0, 2.4, 0), Steam.iron(), 8, 0.3)
	cap.position.y = 2.3
	var light := OmniLight3D.new()
	light.light_color = col.lerp(Color(1.0, 0.75, 0.45), 0.45)
	light.light_energy = 6.0
	light.omni_range = 13.0
	light.omni_attenuation = 0.9
	light.light_volumetric_fog_energy = 1.6
	light.position = Vector3(0, 2.0, 0)
	root.add_child(light)
	# Faint ring on the ground showing the vision radius (own team only).
	var ring := MeshInstance3D.new()
	var t := TorusMesh.new()
	t.inner_radius = SIGHT - 0.12
	t.outer_radius = SIGHT
	t.rings = 64
	t.ring_segments = 3
	ring.mesh = t
	ring.scale = Vector3(1, 0.05, 1)
	ring.position.y = 0.06
	ring.material_override = Steam.glow(col, 0.6)
	ring.transparency = 0.75
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(ring)
	root.scale = Vector3.ONE * 0.01
	var tw := root.create_tween()
	tw.tween_property(root, "scale", Vector3.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if game.fx:
		game.fx.muzzle(p + Vector3(0, 1.8, 0), col)
	if game.get("sfx"):
		game.sfx.at("latch", p, -2.0)
	return {"team": team, "pos": Vector2(p.x, p.z), "t": LIFETIME, "node": root, "light": light, "gear": gear, "ring": ring, "owner": owner, "hp": 3}


func _remove(w: Dictionary) -> void:
	if is_instance_valid(w.node):
		if game.fx:
			game.fx.muzzle(w.node.global_position + Vector3(0, 1.8, 0), Color(1, 0.6, 0.3))
		if game.get("sfx"):
			game.sfx.at("glass", w.node.global_position, -2.0)
		w.node.queue_free()
	wards.erase(w)


## Called by an enemy hero (player F-key or bot) standing next to a revealed ward.
func strike_near(hero) -> bool:
	for w in wards:
		if w.team != hero.team and w.pos.distance_to(hero.flat_pos()) < REVEAL_RANGE + 1.0:
			w.hp -= 1
			if game.get("sfx"):
				game.sfx.at("hit", w.node.global_position, -4.0, 1.2)
			if game.fx:
				game.fx.muzzle(w.node.global_position + Vector3(0, 1.5, 0), Color(1, 0.8, 0.4))
			if w.hp <= 0:
				_remove(w)
				if hero == game.player:
					game.hud.toast("Ward destroyed")
			return true
	return false


func seers_for(team: int) -> Array:
	var out: Array = []
	for w in wards:
		if w.team == team:
			out.append({"p": w.pos, "r": SIGHT})
	return out


func tick(delta: float) -> void:
	for hero in charges.keys():
		if not is_instance_valid(hero):
			charges.erase(hero)
			continue
		var c: Dictionary = charges[hero]
		if c.n < MAX_CHARGES:
			c.t -= delta
			if c.t <= 0.0:
				c.n += 1
				c.t = RECHARGE
	var now := Time.get_ticks_msec() / 1000.0
	var pteam: int = game.player.team if game.player else 0
	for w in wards.duplicate():
		w.t -= delta
		if w.t <= 0.0:
			_remove(w)
			continue
		(w.gear as Node3D).rotate_object_local(Vector3.UP, delta * 3.0)
		var flick := 1.0 + sin(now * 7.0 + w.pos.x) * 0.05 + sin(now * 17.0 + w.pos.y) * 0.04
		# Last 10 s: sputter as the clockwork winds down.
		if w.t < 10.0:
			flick *= 0.55 + 0.45 * absf(sin(now * (4.0 + (10.0 - w.t))))
		(w.light as OmniLight3D).light_energy = 6.0 * flick
		var visible_to_player: bool = w.team == pteam
		if not visible_to_player:
			for u in game.nearby_units(Vector3(w.pos.x, 0, w.pos.y), REVEAL_RANGE):
				if u.team == pteam and u.alive:
					visible_to_player = true
					break
		w.node.visible = visible_to_player
		(w.ring as Node3D).visible = w.team == pteam
