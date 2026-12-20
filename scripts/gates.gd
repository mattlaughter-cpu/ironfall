extends Node
## Contestable lane gates on the top and bot cuts. Minions already take the short route;
## standing on a gate captures it for map control. Top unlocks at 2:00, bot at 3:00, then
## each repeats every 7 minutes. Built into the map before the nav bake with the doors open
## so the short path is in the mesh from minute zero.

const D = preload("res://scripts/data.gd")
const Steam = preload("res://scripts/steam.gd")
const Vic = preload("res://scripts/victorian.gd")
const Unit = preload("res://scripts/unit.gd")

const FIRST_TOP := 120.0
const FIRST_BOT := 180.0
const PERIOD := 420.0
const WARN := 30.0
const CAPTURE := 8.5
const ZONE := 7.5

## Top-lane elbow (blue half of the L at x=-92 / z=-92) and its 180° twin on bot.
const CUTS := [
	{"id": "top", "a": Vector3(-92, 0, -52), "b": Vector3(-52, 0, -92), "lane": "top"},
	{"id": "bot", "a": Vector3(92, 0, 52), "b": Vector3(52, 0, 92), "lane": "bot"},
]

var game
var map
var gates: Array = []   # dicts


static func streets() -> Array:
	var out: Array = []
	for c in CUTS:
		out.append([c.a, c.b])
	return out


## Geometry + closed-door collider, called from map.build() before the nav bake.
static func build_into(map_node) -> Array:
	var out: Array = []
	var brick: Material = Vic.facade(0, 0.0, 0.25, 0.0)
	var stone: Material = Vic.facade(3, 0.0, 0.15)
	var roof: Material = Vic.facade(2, 0.0, 0.1)
	var iron: Material = Steam.iron(1.0)
	var brass: Material = Steam.brass(1.0)
	for spec in CUTS:
		out.append(_one(map_node, spec, brick, stone, roof, iron, brass))
	return out


static func _one(map_node, spec: Dictionary, brick, stone, roof, iron, brass) -> Dictionary:
	var a: Vector3 = spec.a
	var b: Vector3 = spec.b
	var mid: Vector3 = (a + b) * 0.5
	var along := (b - a)
	along.y = 0
	var length := along.length()
	along = along.normalized()
	var side := Vector3(-along.z, 0, along.x)
	var yaw := atan2(along.x, along.z)
	var across := atan2(side.x, side.z)
	var group := Node3D.new()
	group.name = "LaneGate_%s" % spec.id
	group.set_meta("nosym", true)
	map_node.add_child(group)
	# Two round towers flanking the road.
	for sgn in [-1.0, 1.0]:
		var tp: Vector3 = mid + side * sgn * 6.2
		Steam.cyl(group, 2.0, 0.9, tp + Vector3(0, 0.45, 0), stone, 16, 1.85)
		Steam.cyl(group, 1.7, 5.6, tp + Vector3(0, 3.2, 0), brick, 16)
		Steam.cyl(group, 1.85, 0.28, tp + Vector3(0, 5.1, 0), brass, 16)
		Steam.cyl(group, 2.05, 0.3, tp + Vector3(0, 6.15, 0), stone, 16)
		Steam.cyl(group, 2.15, 2.4, tp + Vector3(0, 7.5, 0), roof, 16, 0.08)
		Steam.sphere(group, 0.22, tp + Vector3(0, 8.8, 0), brass)
		map_node.add_box_collider(tp + Vector3(0, 2.4, 0), Vector3(3.6, 4.8, 3.6))
		if map_node.has_method("_mark"):
			map_node._mark(Vector2(tp.x, tp.z), 2.4, 2.4)
	# Iron lintel over the opening.
	var lintel := Steam.box(group, Vector3(1.1, 0.55, 13.2), mid + Vector3(0, 5.35, 0), iron)
	lintel.rotation.y = across
	var gear := Steam.gear(group, mid + Vector3(0, 5.85, 0), Vector3(PI * 0.5, across, 0), 0.85, brass, 12)
	map_node.anim.append({"node": gear, "kind": "spin_y", "speed": 0.5})
	# Two door leaves, hinged at the towers. Closed they fill the road.
	var leaves: Array = []
	for sgn2 in [-1.0, 1.0]:
		var hinge := Node3D.new()
		hinge.position = mid + side * sgn2 * 5.4
		hinge.rotation.y = across
		group.add_child(hinge)
		var leaf := Steam.box(hinge, Vector3(0.22, 4.4, 5.3), Vector3(0, 2.3, -sgn2 * 2.55), iron)
		leaf.name = "Leaf"
		for k in 3:
			Steam.box(hinge, Vector3(0.28, 0.12, 5.1), Vector3(0, 0.7 + k * 1.3, -sgn2 * 2.55), brass)
		Steam.sphere(hinge, 0.16, Vector3(0.2, 2.3, -sgn2 * 0.4), brass)
		# Default path is the cut: doors start open.
		hinge.rotation.y = across + 1.85 * (1.0 if sgn2 < 0.0 else -1.0)
		leaves.append(hinge)
	# Capture ring on the cobbles.
	var ring := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = ZONE
	disc.bottom_radius = ZONE
	disc.height = 0.04
	disc.radial_segments = 48
	ring.mesh = disc
	var rm := StandardMaterial3D.new()
	rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rm.albedo_color = Color(0.85, 0.7, 0.3, 0.22)
	rm.cull_mode = BaseMaterial3D.CULL_DISABLED
	ring.material_override = rm
	ring.position = mid + Vector3(0, 0.06, 0)
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	group.add_child(ring)
	var lamp := Steam.sphere(group, 0.28, mid + Vector3(0, 4.7, 0), Steam.glow(Color(0.9, 0.75, 0.35), 3.0))
	lamp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Door collider stays off so the short path bakes into the navmesh. Capture is control, not a lock.
	var body := StaticBody3D.new()
	body.collision_layer = 0
	body.collision_mask = 0
	body.position = mid + Vector3(0, 2.2, 0)
	body.rotation.y = across
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.6, 4.4, 11.0)
	cs.shape = shape
	body.add_child(cs)
	body.set_meta("nosym", true)
	map_node.static_root.add_child(body)
	# Link kept enabled; there is no baked hole to bridge.
	var link := NavigationLink3D.new()
	link.bidirectional = true
	link.enabled = true
	link.start_position = mid - along * 7.0 + Vector3(0, 0.2, 0)
	link.end_position = mid + along * 7.0 + Vector3(0, 0.2, 0)
	link.set_meta("nosym", true)
	map_node.add_child(link)
	return {
		"id": spec.id, "lane": spec.lane, "a": a, "b": b, "pos": mid, "along": along, "yaw": yaw, "across": across,
		"state": "locked", "owner": -1, "prog": [0.0, 0.0],
		"body": body, "link": link, "leaves": leaves, "lamp": lamp, "ring": ring, "group": group,
	}


func setup(g, built: Array) -> void:
	game = g
	map = g.map
	gates = built


func is_open(_lane: String) -> bool:
	return true


func splice_path(pts: Array, _lane: String) -> Array:
	return pts


func _first(g: Dictionary) -> float:
	return FIRST_TOP if str(g.lane) == "top" else FIRST_BOT


func next_contest_at(g: Dictionary, now: float) -> float:
	var first := _first(g)
	if now < first:
		return first
	var k := int(floor((now - first) / PERIOD))
	var t := first + float(k) * PERIOD
	if now >= t - 0.05:
		t += PERIOD
	return t


func until_contest(g: Dictionary, now: float) -> float:
	if g.state == "contest":
		return 0.0
	return maxf(0.0, next_contest_at(g, now) - now)


func tick(delta: float) -> void:
	if game == null or not game.started or game.over:
		return
	var now: float = game.time
	var host: bool = game.net == null or game.net.mode != game.net.Mode.CLIENT
	for g in gates:
		var first := _first(g)
		var cycle := int(floor((now - first) / PERIOD)) if now >= first else -1
		if host and now < first:
			if g.state != "locked":
				_set_state(g, "locked", -1)
			var until := first - now
			if until <= WARN and not g.get("warned", false):
				g.warned = true
				_say("%s-lane gate unlocks in 0:%02d" % [g.lane.to_upper(), int(ceil(until))])
		elif host and g.state != "contest" and now >= first:
			var until2 := until_contest(g, now)
			if until2 <= WARN and until2 > 0.0 and not g.get("warned", false):
				g.warned = true
				var secs := int(ceil(until2))
				_say("%s-lane gate unlocks in %d:%02d" % [g.lane.to_upper(), secs / 60, secs % 60])
		if host and cycle >= 0 and g.get("cycle", -2) != cycle:
			g.cycle = cycle
			g.warned = false
			g.prog = [0.0, 0.0]
			_set_state(g, "contest", -1)
			_say("%s-lane gate is unlocked — stand on it to capture" % g.lane.to_upper())
			if game.get("sfx"):
				game.sfx.at("bell", g.pos, 0.0, 0.7)
		_tick_one(g, delta, now, host)
	_paint()


func _say(text: String) -> void:
	if game.get("hud"):
		game.hud.announce(text)
	if game.get("net"):
		game.net.ev("say", [text])


func _tick_one(g: Dictionary, delta: float, now: float, host: bool) -> void:
	if now < _first(g):
		return
	if not host:
		return
	if g.state != "contest":
		return
	var n := [0, 0]
	for h in game.heroes:
		if not is_instance_valid(h) or not h.alive:
			continue
		if Vector2(h.global_position.x - g.pos.x, h.global_position.z - g.pos.z).length() <= ZONE + h.radius:
			n[h.team] += 1
	var only := -1
	if n[0] > 0 and n[1] == 0:
		only = 0
	elif n[1] > 0 and n[0] == 0:
		only = 1
	if only >= 0:
		g.prog[only] = minf(1.0, float(g.prog[only]) + delta / CAPTURE)
		g.prog[1 - only] = maxf(0.0, float(g.prog[1 - only]) - delta / (CAPTURE * 1.6))
		if g.prog[only] >= 1.0:
			_set_state(g, "open", only)
			var nm: String = "BLUE" if only == 0 else "RED"
			game.hud.announce("%s holds the %s-lane gate" % [nm, g.lane])
			if game.get("sfx"):
				game.sfx.at("latch", g.pos, 2.0, 0.7)
				game.sfx.at("steam", g.pos, -4.0, 0.8)
			if game.get("net"):
				game.net.ev("say", ["%s holds the %s-lane gate" % [nm, g.lane]])
				game.net.ev("gate", [_pack(g)])
	else:
		# Empty or contested: meters drain slowly.
		var drain := 0.35 if n[0] > 0 and n[1] > 0 else 0.7
		g.prog[0] = maxf(0.0, float(g.prog[0]) - delta / CAPTURE * drain)
		g.prog[1] = maxf(0.0, float(g.prog[1]) - delta / CAPTURE * drain)
	if host and game.get("net") and fposmod(now, 1.0) < delta + 0.02:
		game.net.ev("gate", [_pack(g)])


func _set_state(g: Dictionary, state: String, owner: int) -> void:
	g.state = state
	g.owner = owner
	var body: Node3D = g.body
	if is_instance_valid(body):
		body.collision_layer = 0
	var link: NavigationLink3D = g.link
	if is_instance_valid(link):
		link.enabled = true
	var ang := 1.85
	for i in g.leaves.size():
		var hinge: Node3D = g.leaves[i]
		if not is_instance_valid(hinge):
			continue
		var tw: Tween = hinge.create_tween()
		tw.tween_property(hinge, "rotation:y", float(g.across) + ang * (1.0 if i == 0 else -1.0), 0.55).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	if game and game.get("net") and (game.net.mode != game.net.Mode.CLIENT):
		game.net.ev("gate", [_pack(g)])


func _pack(g: Dictionary) -> Dictionary:
	return {"id": g.id, "state": g.state, "owner": g.owner, "prog": g.prog}


func apply_net(d: Dictionary) -> void:
	for g in gates:
		if g.id == d.id:
			if g.state != d.state or g.owner != d.owner:
				_set_state(g, d.state, d.owner)
			g.prog = d.prog
			return


func _paint() -> void:
	for g in gates:
		var lamp: MeshInstance3D = g.lamp
		var ring: MeshInstance3D = g.ring
		if not is_instance_valid(lamp):
			continue
		var col := Color(0.9, 0.75, 0.35)
		var a := 0.18
		if g.state == "locked":
			col = Color(0.35, 0.32, 0.28)
			a = 0.08
		elif g.state == "contest":
			var p0: float = float(g.prog[0])
			var p1: float = float(g.prog[1])
			if p0 > p1 and p0 > 0.02:
				col = D.TEAM_COLORS[0]
			elif p1 > p0 and p1 > 0.02:
				col = D.TEAM_COLORS[1]
			else:
				col = Color(1.0, 0.85, 0.35)
			a = 0.28 + 0.2 * sin(game.time * 6.0)
		elif g.owner >= 0:
			col = D.TEAM_COLORS[g.owner]
			a = 0.32
		if lamp.material_override is StandardMaterial3D:
			lamp.material_override.emission = col
		if is_instance_valid(ring) and ring.material_override is StandardMaterial3D:
			ring.material_override.albedo_color = Color(col.r, col.g, col.b, a)


func nearest_contest(pos: Vector3, reach: float):
	var best = null
	var bd := reach
	for g in gates:
		if g.state != "contest":
			continue
		var d := Vector2(pos.x - g.pos.x, pos.z - g.pos.z).length()
		if d < bd:
			bd = d
			best = g
	return best
