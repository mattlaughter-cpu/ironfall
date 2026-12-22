extends RefCounted
## Bot brain for a hero. Lanes behind its minion wave, last-hits, respects turret range,
## trades with enemy heroes when ahead, uses abilities, retreats and recalls when low,
## shops in base, and (jungler) clears camps and ganks.

const D = preload("res://scripts/data.gd")
const Unit = preload("res://scripts/unit.gd")
const Abilities = preload("res://scripts/abilities.gd")

const SKILL_ORDER := ["R", "Q", "E", "W"]
const BUILDS := {
	"vanguard": ["plate1", "melee1", "repair", "melee2d", "plate2", "core1", "melee3d", "core2", "plate3"],
	"razor": ["melee1", "servo1", "repair", "melee2d", "mob1", "servo2", "mob2", "melee3d", "core2"],
	"longbow": ["ball1", "servo1", "repair", "ball2", "mob1", "servo2", "mob2", "ball3", "core2"],
	"icebox": ["energy1", "plate1", "repair", "energy2c", "mob1", "plate2", "mob2", "energy3c", "core2"],
	"tesla": ["energy1", "plate1", "repair", "energy2c", "mob1", "plate2", "mob2", "energy3c", "core2"],
	"ironclad": ["plate1", "ball1", "repair", "plate2b", "core1", "ball2b", "core2b", "plate3b", "ball3b"],
	"coil": ["energy1", "mob1", "repair", "energy2c", "mob2", "core1", "core2", "energy3c", "servo2"],
	"mantlet": ["energy1", "plate1", "repair", "energy2c", "plate2", "core1", "core2", "energy3c", "plate3"],
	"lark": ["ball1", "mob1", "repair", "ball2", "mob2", "core1", "ball3", "core2", "mob3"],
	"hex": ["energy1", "mob1", "repair", "energy2c", "mob2", "core1", "core2", "energy3c", "servo2"],
	"sledge": ["plate1", "melee1", "repair", "melee2d", "plate2c", "core1", "melee3d", "core2b", "plate3c"],
	"dozer": ["plate1", "melee1", "repair", "melee2d", "plate2c", "core1", "melee3d", "core2b", "plate3c"],
	"zephyr": ["energy1", "mob1", "repair", "energy2c", "ball1", "mob2", "ball2b", "energy3c", "mob3"],
	"aegis": ["mend1", "energy1", "repair", "mend2", "mob1", "energy2c", "mob2", "mend3", "plate2"],
	"odachi": ["melee1", "servo1", "repair", "melee2d", "mob1", "servo2", "plate2", "melee3d", "mob2"],
	"ronin": ["melee1", "servo1", "repair", "melee2d", "mob1", "servo2", "mob2", "melee3d", "core2"],
	"hound": ["melee1", "servo1", "repair", "melee2e", "mob1", "plate1", "mob2", "melee3e", "plate2"],
	"salve": ["mend1", "energy1", "repair", "energy2c", "mend2", "mob1", "mend3", "core2", "mob2"],
	"lodestone": ["plate1", "melee1", "repair", "melee2d", "plate2c", "core1", "melee3d", "core2b", "plate3c"],
	"rattler": ["ball1", "servo1", "repair", "ball2b", "plate1", "servo2", "plate2", "ball3b", "core2"],
	"tinker": ["energy1", "plate1", "repair", "energy2c", "ball1", "ball2b", "core2", "energy3c", "plate2"],
	"chrono": ["energy1", "mob1", "repair", "energy2c", "mob2", "core1", "core2", "energy3c", "servo2"],
	"bellows": ["energy1", "melee1", "repair", "energy2c", "plate1", "plate2", "energy3c", "core2", "plate3"],
}

var h
var game
var state := "lane"
var think_t := 0.0
var camp_i := 0
var shop_done := false
var aggression := 0.0


func setup(hero, g) -> void:
	h = hero
	game = g
	aggression = randf_range(-0.1, 0.15)
	spend_points()


func spend_points() -> void:
	var guard := 0
	while h.skill_points > 0 and guard < 8:
		guard += 1
		var done := false
		for s in SKILL_ORDER:
			if h.rank_up(s):
				done = true
				break
		if not done:
			break


func tick(delta: float) -> void:
	think_t -= delta
	if think_t > 0.0:
		return
	think_t = randf_range(0.18, 0.3)
	if not h.alive or h.recall_t >= 0.0:
		return
	if game.in_fountain(h):
		_shop()
	var hp_pct: float = h.hp / h.max_hp
	var threats := _enemy_heroes_near(22.0)
	var allies := _allied_heroes_near(20.0)
	# Retreat logic.
	if hp_pct < 0.28 or (hp_pct < 0.45 and threats.size() > allies.size() + 1):
		_retreat(threats)
		return
	if _tend_wounded():
		return
	if state == "retreat":
		if hp_pct > 0.9 or game.in_fountain(h) and hp_pct > 0.85:
			state = "lane"
			shop_done = false
		else:
			_retreat(threats)
			return
	# Fight an enemy hero when it's a good trade.
	var foe = _pick_hero_target(threats, allies)
	if foe != null:
		_fight(foe)
		return
	if _pickup_logic(hp_pct, threats):
		return
	if _gate_logic(hp_pct, threats):
		return
	if _ward_logic():
		return
	if h.role == "jungle" and game.time < 60.0 * 14.0:
		_jungle()
		return
	_lane()


# ---------------------------------------------------------------------------------------------

## Detour to a nearby repair / fuel cube when hurt or dry and nobody hostile is close.
func _pickup_logic(hp_pct: float, threats: Array) -> bool:
	if game.get("pickups") == null or not threats.is_empty():
		return false
	var c = null
	if hp_pct < 0.65:
		c = game.pickups.nearest("repair", h.global_position, 28.0)
	if c == null and h.max_energy > 0.0 and h.energy / h.max_energy < 0.35:
		c = game.pickups.nearest("fuel", h.global_position, 24.0)
	if c == null:
		return false
	state = "pickup"
	h.order_move(c.pos)
	return true


## Walk onto a live contest if we're near it and not dying. Prefer our lane's gate.
func _gate_logic(hp_pct: float, threats: Array) -> bool:
	if game.gates == null or hp_pct < 0.38:
		return false
	var g = game.gates.nearest_contest(h.global_position, 42.0)
	if g == null:
		return false
	# Don't abandon a real fight in the lane for a far gate.
	if not threats.is_empty() and h.dist_to(threats[0]) < 14.0:
		return false
	state = "gate"
	h.order_move(g.pos)
	return true


var _ward_t := randf_range(40.0, 90.0)

## Smash revealed enemy wards in reach; every so often drop a ward at the jungle edge nearby.
func _ward_logic() -> bool:
	if game.wards.strike_near(h):
		h.stop()
		return true
	_ward_t -= 0.25
	if _ward_t <= 0.0 and game.wards.can_place(h):
		_ward_t = randf_range(70.0, 130.0)
		var a := randf() * TAU
		var p: Vector3 = h.global_position + Vector3(cos(a), 0, sin(a)) * 8.0
		game.wards.place(h, p)
	return false


func _enemy_heroes_near(r: float) -> Array:
	var out: Array = []
	for o in game.nearby_units(h.global_position, r):
		if o.kind == Unit.Kind.HERO and h.is_enemy(o) and o.visible_to[h.team]:
			out.append(o)
	return out


func _allied_heroes_near(r: float) -> Array:
	var out: Array = []
	for o in game.nearby_units(h.global_position, r):
		if o.kind == Unit.Kind.HERO and o.team == h.team and o != h and o.alive:
			out.append(o)
	return out


func _under_enemy_tower(p: Vector3) -> Object:
	for s in game.structures:
		if s.alive and s.team != h.team and s.is_turret() and Vector2(s.global_position.x - p.x, s.global_position.z - p.z).length() < s.attack_range + s.radius + 2.0:
			return s
	return null


func _tower_safe(tower) -> bool:
	# Safe to stand in a turret's range only while our minions are there to tank and it isn't
	# already shooting us.
	if tower == null:
		return true
	if tower.target == h:
		return false
	var tankers := 0
	for o in game.nearby_units(tower.global_position, tower.attack_range + tower.radius):
		if o.kind == Unit.Kind.MINION and o.team == h.team:
			tankers += 1
	return tankers >= 2


func _pick_hero_target(threats: Array, allies: Array):
	if threats.is_empty():
		return null
	var best = null
	var best_score := -INF
	for e in threats:
		var my: float = h.hp / h.max_hp + h.level * 0.04 + allies.size() * 0.2 + aggression
		var their: float = e.hp / e.max_hp + e.level * 0.04
		var score: float = my - their
		var tower = _under_enemy_tower(e.global_position)
		if tower != null and not _tower_safe(tower):
			score -= 0.6
		if e.hp / e.max_hp < 0.3:
			score += 0.35
		if score > best_score:
			best_score = score
			best = e
	if best_score > 0.12:
		return best
	return null


func _tend_wounded() -> bool:
	var mend := false
	for slot in ["Q", "W", "E", "R"]:
		if h.ranks[slot] > 0 and h.ability(slot).kind in ["mend", "aid"]:
			mend = true
	if not mend:
		return false
	var worst = null
	var worst_p := 0.72
	if h.hp / h.max_hp < worst_p:
		worst = h
		worst_p = h.hp / h.max_hp
	for a in _allied_heroes_near(16.0):
		var p: float = a.hp / a.max_hp
		if p < worst_p:
			worst = a
			worst_p = p
	if worst != null and h.can_cast("Q"):
		h.cast("Q", worst.global_position, worst)
		return true
	return false


func _fight(e) -> void:
	_use_abilities(e)
	for id in h.items:
		var it: Dictionary = D.ITEMS[id]
		if it.has("active") and h.dist_to(e) <= float(it.get("active_range", 6.0)):
			h.use_active(id)
			break
	if h.can_target(e):
		h.order_attack(e)


func _use_abilities(e) -> void:
	var dist: float = h.dist_to(e)
	for slot in ["R", "Q", "E", "W"]:
		if not h.can_cast(slot):
			continue
		var support: String = h.ability(slot).kind
		if support == "wall":
			# Cut off a chase: drop the wall between us and the pursuer.
			if h.hp / h.max_hp < 0.6 and dist < 14.0 and e.kind == Unit.Kind.HERO:
				h.cast(slot, h.global_position.lerp(e.global_position, 0.5))
				return
			continue
		if support == "aid":
			if dist <= float(h.ability(slot).range) and e.kind == Unit.Kind.HERO:
				h.cast(slot, e.global_position, e)
				return
			continue
		if support == "ally_shield":
			var hurt = h
			for ally in _allied_heroes_near(float(h.ability(slot).range)):
				if ally.hp / ally.max_hp < hurt.hp / hurt.max_hp:
					hurt = ally
			if hurt.hp / hurt.max_hp < 0.7:
				h.cast(slot, hurt.global_position, hurt)
				return
			continue
		var a: Dictionary = h.ability(slot)
		var kind: String = a.kind
		var aim := Abilities.aim_type(h, slot)
		var rng: float = float(h.ability_value(slot, "range", h.ability_value(slot, "radius", 6.0)))
		var lead: Vector3 = e.global_position
		match aim:
			"direction":
				if dist <= rng * 0.9:
					h.cast(slot, lead, e)
					return
			"point":
				if kind == "blink" or kind == "anchor_blink" or kind == "ward_warp":
					continue  # saved for escapes
				if dist <= rng:
					h.cast(slot, lead, e)
					return
			"unit":
				if kind == "execute" and e.hp / e.max_hp > 0.45:
					continue
				if dist <= rng:
					h.cast(slot, lead, e)
					return
			"self":
				if kind == "shield" and h.hp / h.max_hp < 0.75:
					h.cast(slot, h.global_position)
					return
				if kind == "nova" and dist <= float(a.radius) * 0.9:
					h.cast(slot, h.global_position)
					return
				if kind == "haste" and dist <= h.attack_range + 8.0:
					h.cast(slot, h.global_position)
					return
				if kind == "empower" and dist <= h.attack_range + 2.5:
					h.cast(slot, h.global_position)
					return
				if kind == "blade_storm" and dist <= float(a.radius) * 0.8:
					h.cast(slot, h.global_position)
					return
				if kind == "voltaic" and dist <= 14.0 and h.hp / h.max_hp < 0.8:
					h.cast(slot, h.global_position)
					return
				if kind == "launch" and dist < 12.0 and h.global_position.y < 1.0:
					h.cast(slot, h.global_position)
					return
				if kind == "turret_lock" and not h.buffs.has("turret_mode") and dist <= h.attack_range + 6.0:
					h.cast(slot, h.global_position)
					return
				if kind == "gravity" and dist <= float(h.ability_value(slot, "radius", 9.0)) * 0.85:
					h.cast(slot, h.global_position)
					return
				if kind == "rewind" and h.hp / h.max_hp < 0.4 and not (h.get_meta("rewind_hist", []) as Array).is_empty():
					h.cast(slot, h.global_position)
					return
				if kind == "clamps" and (not h.slows.is_empty() or (dist > h.attack_range + 1.0 and dist < 16.0)):
					h.cast(slot, h.global_position)
					return


func _retreat(threats: Array) -> void:
	state = "retreat"
	var home: Vector3 = h.spawn_point
	if threats.is_empty():
		if not game.in_fountain(h) and h.recall_t < 0.0:
			h.start_recall()
		return
	# Escape tools.
	for slot in ["E", "W", "Q"]:
		if h.can_cast(slot):
			var k: String = h.ability(slot).kind
			if k in ["blink", "anchor_blink", "haste", "shield", "clamps", "voltaic", "rewind"]:
				var dir: Vector3 = (home - h.global_position).normalized()
				h.cast(slot, h.global_position + dir * 12.0)
				break
	h.order_move(home)


func _shop() -> void:
	if shop_done:
		return
	var build: Array = BUILDS.get(h.hero_id, [])
	var guard := 0
	while guard < 6:
		guard += 1
		var bought := false
		for id in build:
			if id in h.items:
				continue
			# Skip tiers already surpassed.
			var superseded := false
			for owned in h.items:
				if D.ITEMS[owned].get("from", "") == id:
					superseded = true
			if superseded:
				continue
			if id == "repair" and game.time > 600.0:
				continue
			if h.can_buy(id) == "":
				h.buy(id)
				bought = true
				break
		if not bought:
			break
	shop_done = true


# ---------------------------------------------------------------------------------------------
# Laning
# ---------------------------------------------------------------------------------------------

func _lane_name() -> String:
	return {"top": "top", "mid": "mid", "bot": "bot", "support": "bot", "jungle": "mid"}[h.role]


func _progress(pts: Array, p: Vector3) -> float:
	var best_d := INF
	var best_s := 0.0
	var acc := 0.0
	for i in pts.size() - 1:
		var a: Vector3 = pts[i]
		var b: Vector3 = pts[i + 1]
		var ab := b - a
		var t := clampf((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
		var q := a + ab * t
		var d := q.distance_to(Vector3(p.x, 0, p.z))
		if d < best_d:
			best_d = d
			best_s = acc + ab.length() * t
		acc += ab.length()
	return best_s


func _point_at(pts: Array, s: float) -> Vector3:
	var acc := 0.0
	for i in pts.size() - 1:
		var a: Vector3 = pts[i]
		var b: Vector3 = pts[i + 1]
		var l := a.distance_to(b)
		if s <= acc + l:
			return a.lerp(b, (s - acc) / l)
		acc += l
	return pts[pts.size() - 1]


func _lane() -> void:
	state = "lane"
	var lane := _lane_name()
	var pts: Array = game.map.lane_path(lane, h.team)
	if game.gates:
		pts = game.gates.splice_path(pts, lane)
	# Our wave front and the enemy wave.
	var front := -INF
	var my_minions: Array = []
	for o in game.units:
		if is_instance_valid(o) and o.alive and o.kind == Unit.Kind.MINION and o.lane == lane:
			if o.team == h.team:
				my_minions.append(o)
				front = maxf(front, _progress(pts, o.global_position))
	# Last-hit / farm.
	var best = null
	var best_score := INF
	for o in game.nearby_units(h.global_position, h.attack_range + 14.0):
		if not h.can_target(o):
			continue
		if o.kind == Unit.Kind.MINION:
			var tower = _under_enemy_tower(o.global_position)
			if tower != null and not _tower_safe(tower):
				continue
			var lasthit: bool = o.hp <= h.ad * 100.0 / (100.0 + o.armor) * 1.05
			var score: float = h.dist_to(o) + (0.0 if lasthit else 40.0) + o.hp * 0.02
			if score < best_score:
				best_score = score
				best = o
		elif o.kind == Unit.Kind.STRUCTURE and _tower_safe(o if o.is_turret() else null) and my_minions.size() >= 2:
			var score2: float = 60.0 + h.dist_to(o)
			if score2 < best_score:
				best_score = score2
				best = o
	if best != null:
		h.order_attack(best)
		# Waveclear with abilities when mana allows.
		if h.energy > h.max_energy * 0.6 and best.kind == Unit.Kind.MINION:
			for slot in ["Q", "E"]:
				if h.can_cast(slot) and h.ability(slot).kind in ["skillshot", "nova", "dash_through", "gatling", "cluster", "pendulum", "cone", "icebeam"] and randf() < 0.3:
					h.cast(slot, best.global_position, best)
					break
		return
	# No targets: hold position behind our wave (or at our outer turret early).
	var hold := 0.0
	if front > -INF:
		hold = front - (3.0 if h.melee else 8.0)
	else:
		hold = _own_outer_progress(lane, pts) - 4.0
	var want := _point_at(pts, maxf(hold, 0.0))
	var tw = _under_enemy_tower(want)
	if tw != null and not _tower_safe(tw):
		want = _point_at(pts, maxf(_progress(pts, tw.global_position) - tw.attack_range - 6.0, 0.0))
	if h.flat_pos().distance_to(Vector2(want.x, want.z)) > 3.0:
		h.order_move(want + Vector3(randf_range(-2, 2), 0, randf_range(-2, 2)))


func _own_outer_progress(lane: String, pts: Array) -> float:
	var best := 0.0
	for s in game.structures:
		if s.team == h.team and s.lane == lane and s.alive and s.is_turret():
			best = maxf(best, _progress(pts, s.global_position))
	return best


# ---------------------------------------------------------------------------------------------
# Jungle
# ---------------------------------------------------------------------------------------------

func _jungle() -> void:
	state = "jungle"
	# Gank a low visible enemy hero not under its turret.
	for e in _enemy_heroes_near(45.0):
		if e.hp / e.max_hp < 0.5 and _under_enemy_tower(e.global_position) == null:
			_fight(e)
			return
	var mine: Array = []
	for rec in game.camps:
		if rec.type == "boss" and h.level < 9:
			continue
		var side_ok: bool = (rec.pos.z - rec.pos.x > 0) == (h.team == D.TEAM_BLUE) or rec.type == "boss"
		if not side_ok:
			continue
		var alive := false
		for m in rec.members:
			if is_instance_valid(m) and m.alive:
				alive = true
		if alive:
			mine.append(rec)
	if mine.is_empty():
		_lane()
		return
	var weight := {"scrap": 0.0, "sentry": 20.0 if h.level < 3 else 0.0, "buff": 45.0 if h.level < 4 else 0.0, "boss": 200.0}
	mine.sort_custom(func(a, b): return h.global_position.distance_to(a.pos) + weight[a.type] < h.global_position.distance_to(b.pos) + weight[b.type])
	var rec = mine[0]
	for m in rec.members:
		if is_instance_valid(m) and m.alive:
			if not m.visible_to[h.team]:
				if h.flat_pos().distance_to(Vector2(rec.pos.x, rec.pos.z)) > 3.0:
					h.order_move(rec.pos)
				return
			h.order_attack(m)
			if h.dist_to(m) < 8.0:
				for slot in ["Q", "E"]:
					if h.can_cast(slot) and h.energy > h.max_energy * 0.4:
						h.cast(slot, m.global_position, m)
						break
			return
