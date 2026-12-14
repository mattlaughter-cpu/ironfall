extends Node3D
## Map pickups: floating glass cubes on brass plinths, mirrored on both halves of the map.
##   repair (green, a white cross): restores 30% max HP + 80
##   fuel   (blue, a fuel drop):    restores 40% max energy + 60
## Any hero who walks onto one takes it, but only if they need it (no wasting a full-health
## walk-over). Taken cubes respawn after RESPAWN seconds; the plinth ring brightens as it nears.

const Steam = preload("res://scripts/steam.gd")
const D = preload("res://scripts/data.gd")

const RESPAWN := 60.0
const RADIUS := 1.8
const COLORS := {"repair": Color(0.35, 1.0, 0.45), "fuel": Color(0.3, 0.62, 1.0)}

var game: Node
var taken := {"repair": 0, "fuel": 0}
var cubes: Array = []   # {kind, pos: Vector3, up: bool, t: float, node, cube, light, ring_mat, phase}


func setup(g: Node) -> void:
	game = g


## Blue-half spots (mirrored for red). Canal spots are given as a distance along the canal.
func build() -> void:
	var map = game.map
	var spots := [
		["repair", Vector3(-64, 0, -8)],        # western side street
		["repair", Vector3(8, 0, 72)],          # southern side street
		["repair", map.canal_point(-50.0)],     # canal bed, below the boss pit
		["fuel", Vector3(-34, 0, 52)],          # north-south alley street
		["fuel", Vector3(-50, 0, 34)],          # east-west alley street
		["fuel", map.canal_point(-24.0)],       # canal bed, near the mid bridge
	]
	var nav_map: RID = get_world_3d().navigation_map
	for sp in spots:
		for side in 2:
			var p: Vector3 = sp[1] if side == 0 else map.mirror(sp[1])
			var snapped := NavigationServer3D.map_get_closest_point(nav_map, p)
			if Vector2(snapped.x - p.x, snapped.z - p.z).length() > 1.5:
				print("pickup %s at %s off the navmesh, snapped to %s" % [sp[0], str(p.round()), str(snapped.round())])
			p = Vector3(snapped.x, 0, snapped.z)
			cubes.append(_build(sp[0], p))
	print("pickups: %d" % cubes.size())


func _glass(col: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(col.r * 0.4, col.g * 0.4, col.b * 0.4, 0.22)
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = 0.55
	m.roughness = 0.08
	m.metallic = 0.2
	m.rim_enabled = true
	m.rim = 1.0
	m.rim_tint = 0.8
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


func _glow(col: Color, e: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = e
	return m


func _build(kind: String, p: Vector3) -> Dictionary:
	var col: Color = COLORS[kind]
	var root := Node3D.new()
	root.position = p
	add_child(root)
	# Plinth: iron drum with a brass band and a glowing ring set into the top.
	Steam.cyl(root, 0.95, 0.32, Vector3(0, 0.16, 0), Steam.iron(1.0), 8)
	Steam.band(root, 0.97, Vector3(0, 0.3, 0), Steam.brass(), 0.08)
	var ring_mat := _glow(col, 2.0)
	var ring := TorusMesh.new()
	ring.inner_radius = 0.62
	ring.outer_radius = 0.72
	ring.rings = 32
	ring.ring_segments = 6
	var rmi := MeshInstance3D.new()
	rmi.mesh = ring
	rmi.material_override = ring_mat
	rmi.position = Vector3(0, 0.34, 0)
	root.add_child(rmi)
	for k in 4:
		var a := TAU * k / 4.0 + PI * 0.25
		Steam.cyl(root, 0.08, 0.14, Vector3(cos(a), 0.0, sin(a)) * 0.82 + Vector3(0, 0.38, 0), Steam.brass(), 6)
	# The cube: glass block in a brass frame, with the icon floating inside.
	var cube := Node3D.new()
	cube.position = Vector3(0, 1.55, 0)
	root.add_child(cube)
	var gl := BoxMesh.new()
	gl.size = Vector3(1.0, 1.0, 1.0)
	var gmi := MeshInstance3D.new()
	gmi.mesh = gl
	gmi.material_override = _glass(col)
	gmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cube.add_child(gmi)
	var fr := Steam.brass()
	var h := 0.52
	for ax in 3:
		for sx in [-1.0, 1.0]:
			for sy in [-1.0, 1.0]:
				var size := Vector3(0.07, 0.07, 0.07)
				var pos := Vector3.ZERO
				match ax:
					0:
						size.x = 1.11
						pos = Vector3(0, sx * h, sy * h)
					1:
						size.y = 1.11
						pos = Vector3(sx * h, 0, sy * h)
					2:
						size.z = 1.11
						pos = Vector3(sx * h, sy * h, 0)
				Steam.box(cube, size, pos, fr)
	var icon_mat := _glow(Color(1, 1, 1) if kind == "repair" else Color(1.0, 0.78, 0.3), 4.0)
	icon_mat.no_depth_test = true   # the icon shows through the glass and frame
	icon_mat.render_priority = 2
	if kind == "repair":
		for axis in 3:
			var a := Vector3(0.22, 0.22, 0.22)
			a[axis] = 0.72
			Steam.box(cube, a, Vector3.ZERO, icon_mat)
	else:
		# Fuel drop: a sphere with a cone on top.
		Steam.sphere(cube, 0.24, Vector3(0, -0.1, 0), icon_mat)
		Steam.cyl(cube, 0.235, 0.38, Vector3(0, 0.22, 0), icon_mat, 14, 0.0)
	var light := OmniLight3D.new()
	light.light_color = col
	light.light_energy = 3.0
	light.omni_range = 7.0
	light.shadow_enabled = false
	light.position = Vector3(0, 1.4, 0)
	root.add_child(light)
	return {"kind": kind, "pos": p, "up": true, "t": 0.0, "node": root, "cube": cube, "light": light, "ring_mat": ring_mat, "phase": randf() * TAU}


func available(kind: String) -> Array:
	return cubes.filter(func(c): return c.up and c.kind == kind)


## Nearest available cube of `kind` to p within max_d, or null.
func nearest(kind: String, p: Vector3, max_d: float):
	var best = null
	var bd := max_d
	for c in cubes:
		if c.up and c.kind == kind:
			var d: float = Vector2(c.pos.x - p.x, c.pos.z - p.z).length()
			if d < bd:
				bd = d
				best = c
	return best


func _wants(c: Dictionary, hero) -> bool:
	if c.kind == "repair":
		return hero.hp < hero.max_hp - 1.0
	return hero.max_energy > 0.0 and hero.energy < hero.max_energy - 1.0


func _take(c: Dictionary, hero) -> void:
	c.up = false
	if game.net.is_host():
		game.net.ev("pickup", [cubes.find(c), hero.net_id])
	c.t = RESPAWN
	taken[c.kind] += 1
	c.cube.visible = false
	var col: Color = COLORS[c.kind]
	var at: Vector3 = c.pos + Vector3(0, 1.45, 0)
	if c.kind == "repair":
		game.heal(null, hero, hero.max_hp * 0.3 + 80.0)
	else:
		var got: float = minf(hero.max_energy - hero.energy, hero.max_energy * 0.4 + 60.0)
		hero.energy += got
		game.fx.float_text(hero.global_position + Vector3(0, hero.height + 0.8, 0), "+%d fuel" % int(round(got)), Color(0.5, 0.75, 1.0), 60)
		game.fx.blink(hero.global_position + Vector3(0, hero.height * 0.5, 0), col)
	game.fx.shockwave(c.pos + Vector3(0, 0.4, 0), 2.6, col)
	game.fx.blink(at, col)
	if game.get("sfx"):
		game.sfx.at("field" if c.kind == "repair" else "steam", c.pos, -4.0, 1.3)


func tick(delta: float) -> void:
	# Build once the navigation map has synchronised (queries before that return the origin).
	if cubes.is_empty():
		# Probe a point on the top lane: until the baked mesh is in the map it snaps to the origin.
		var probe := NavigationServer3D.map_get_closest_point(get_world_3d().navigation_map, Vector3(-92, 0, 0))
		if game.time > 0.25 and probe.length() > 10.0:
			build()
		return
	var now: float = game.time
	for c in cubes:
		if c.up:
			# Bob and turn.
			c.cube.position.y = 1.55 + sin(now * 2.2 + c.phase) * 0.12
			c.cube.rotation = Vector3(0.35, now * 1.3 + c.phase, 0.2)
			c.light.light_energy = 3.0 + sin(now * 3.0 + c.phase) * 0.5
			c.ring_mat.emission_energy_multiplier = 2.0
			for h in ([] if game.net.is_client() else game.heroes):
				if is_instance_valid(h) and h.alive:
					var hp: Vector3 = h.global_position
					if Vector2(hp.x - c.pos.x, hp.z - c.pos.z).length() < RADIUS and _wants(c, h):
						_take(c, h)
						break
		else:
			c.t -= delta
			var k: float = 1.0 - clampf(c.t / RESPAWN, 0.0, 1.0)
			c.ring_mat.emission_energy_multiplier = 0.15 + k * k * 1.4
			c.light.light_energy = k * 0.6
			if c.t <= 0.0:
				c.up = true
				c.cube.visible = true
				c.cube.scale = Vector3.ONE * 0.05
				var tw: Tween = c.cube.create_tween()
				tw.tween_property(c.cube, "scale", Vector3.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
