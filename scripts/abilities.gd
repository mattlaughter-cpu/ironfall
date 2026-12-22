extends RefCounted
## Ability implementations, keyed by the "kind" field in data.gd. Each returns true if it fired.

const D = preload("res://scripts/data.gd")
const Unit = preload("res://scripts/unit.gd")

## How the player aims each kind: "direction" (skillshot line), "point" (ground target),
## "unit" (enemy under/near cursor), "self" (instant).
const AIM := {
	"dash_strike": "direction", "dash_through": "direction", "skillshot": "direction",
	"leap_slam": "point", "barrage": "point", "field": "point", "blink": "point",
	"execute": "unit", "chain": "unit",
	"shield": "self", "nova": "self", "haste": "self",
	"snipe": "direction", "hook": "direction", "oil": "point", "anchor_blink": "point", "jammer": "point",
	"voltaic": "self", "clamps": "self", "breach": "unit",
	"whirlwind": "direction",
	"mend": "ally", "mend_field": "point", "panacea": "point", "gravity": "self", "cone": "direction", "icebeam": "direction", "iceberg": "point",
	"gatling": "direction", "cluster": "point", "airstrike": "direction", "turret": "point",
	"pendulum": "direction", "rewind": "self", "timestop": "point", "ward_warp": "point", "turret_lock": "self", "launch": "self", "grapple": "point", "empower": "self", "blade_storm": "self", "aid": "ally", "ally_shield": "ally", "wall": "point",
}


static func aim_type(hero, slot: String) -> String:
	return AIM.get(hero.spec.abilities[slot].kind, "self")


static func cast_range(hero, slot: String) -> float:
	return float(hero.ability_value(slot, "range", 0.0))


static func dmg(hero, slot: String) -> float:
	var base := float(hero.ability_value(slot, "dmg", 0.0))
	base += hero.ad * float(hero.ability_value(slot, "ad_ratio", 0.0))
	base += hero.ap * float(hero.ability_value(slot, "ap_ratio", 0.0))
	return base


static func _clamp_point(hero, point: Vector3, rng: float) -> Vector3:
	var from: Vector3 = hero.global_position
	var d := point - from
	d.y = 0
	if d.length() > rng:
		d = d.normalized() * rng
	return from + d


## Walk from `from` toward `to`. If the click is inside a building or off the mesh, stop at the wall.
static func _stop_at_wall(g, from: Vector3, to: Vector3) -> Vector3:
	var map_rid: RID = g.get_world_3d().navigation_map
	from = Vector3(from.x, 0, from.z)
	to = Vector3(to.x, 0, to.z)
	var snap := NavigationServer3D.map_get_closest_point(map_rid, to)
	snap = Vector3(snap.x, 0, snap.z)
	if Vector2(snap.x - to.x, snap.z - to.z).length() <= 0.35:
		var path := NavigationServer3D.map_get_path(map_rid, from, snap, true)
		if path.size() >= 2:
			var end: Vector3 = path[path.size() - 1]
			if Vector2(end.x - snap.x, end.z - snap.z).length() > 2.0:
				return Vector3(end.x, 0, end.z)
			return snap
		return from
	var last := from
	for i in 16:
		var p: Vector3 = from.lerp(to, float(i + 1) / 16.0)
		var s := NavigationServer3D.map_get_closest_point(map_rid, p)
		if Vector2(s.x - p.x, s.z - p.z).length() > 0.35:
			return last
		last = Vector3(s.x, 0, s.z)
	return last


static func _dir(hero, point: Vector3) -> Vector3:
	var d: Vector3 = point - hero.global_position
	d.y = 0
	if d.length() < 0.1:
		d = Vector3(sin(hero.facing), 0, cos(hero.facing))
	return d.normalized()


static func cast(hero, slot: String, point: Vector3, unit) -> bool:
	var a: Dictionary = hero.spec.abilities[slot]
	var g = hero.game
	var col: Color = D.TEAM_COLORS[hero.team]
	match a.kind:
		"dash_strike":
			var dir := _dir(hero, point)
			var rng := float(a.range)
			var hit := {"done": false}
			var dmg_v := dmg(hero, slot)
			var stun := float(hero.ability_value(slot, "stun", 0.5))
			var rad := float(a.radius)
			var on_end := func(h):
				g.fx.shockwave(h.global_position, rad * 0.6, col)
			var on_step := func(h):
				if hit.done:
					return
				for o in g.enemies_near(h, h.global_position, rad * 0.6):
					hit.done = true
					g.deal_damage(h, o, dmg_v, Unit.DmgType.PHYSICAL, true)
					o.apply_stun(stun)
					g.fx.explosion(o.global_position, 1.4, col)
					h.dash.t = h.dash.dur
					break
			if hero.spec.get("hammer", false):
				hero.set_meta("swing_t0", g.time)
				on_end = func(h):
					g.fx.shockwave(h.global_position, rad * 0.6, col)
					g.fx.debris_burst(h.global_position + Vector3(sin(h.facing), 0, cos(h.facing)) * 1.5, rad * 0.45, 10)
			hero.start_dash(hero.global_position + dir * rng, rng / 30.0 if hero.spec.get("hammer", false) else rng / 42.0, 0.0, on_end, on_step)
			g.fx.thruster_trail(hero, col)
			return true
		"whirlwind":
			var dir := _dir(hero, point)
			var dist := float(a.range)
			var rad := float(hero.ability_value(slot, "radius", 4.0))
			var ticks := int(hero.ability_value(slot, "ticks", 3))
			var dmg_v := dmg(hero, slot)
			var dur := 0.22 * ticks
			var last := {}
			var spin := func(h):
				var now: float = h.game.time
				g.fx.shockwave(h.global_position, rad * 0.6, col)
				for o in g.enemies_near(h, h.global_position, rad):
					if o.kind == Unit.Kind.STRUCTURE:
						continue
					if now - float(last.get(o, -9.0)) < 0.2:
						continue
					last[o] = now
					g.deal_damage(h, o, dmg_v, Unit.DmgType.PHYSICAL, true)
					g.fx.slash(o.global_position + Vector3(0, o.height * 0.4, 0), col)
			hero.start_dash(hero.global_position + dir * dist, dur, 0.0, null, spin)
			g.fx.thruster_trail(hero, col)
			return true
		"dash_through":
			var dir := _dir(hero, point)
			var rng := float(a.range)
			var hits := {}
			var dmg_v := dmg(hero, slot)
			var w := float(a.width)
			var first_mult := float(a.get("first_mult", 1.0))
			var repeat_mult := float(a.get("repeat_mult", first_mult))
			var window := float(a.get("repeat_window", 0.0))
			var on_step2 := func(h):
				for o in g.enemies_near(h, h.global_position, w):
					if not hits.has(o):
						hits[o] = true
						var mult := first_mult
						if window > 0.0:
							var id: int = o.get_instance_id()
							if g.time - float(h.dash_marks.get(id, -INF)) < window:
								mult = repeat_mult
							else:
								h.dash_marks[id] = g.time
						g.deal_damage(h, o, dmg_v * mult, Unit.DmgType.PHYSICAL, true)
						g.fx.slash(o.global_position, col)
			hero.start_dash(hero.global_position + dir * rng, rng / 50.0, float(a.get("hop", 0.0)), null, on_step2)
			g.fx.thruster_trail(hero, col)
			return true
		"skillshot":
			var dir := _dir(hero, point)
			g.spawn_skillshot(hero, dir, float(a.range), float(a.width), float(a.speed), dmg(hero, slot), bool(a.get("pierce", false)), float(a.get("explode", 0.0)), Unit.DmgType.MAGIC if a.has("ap_ratio") else Unit.DmgType.PHYSICAL, bool(a.get("rocket", false)))
			hero._anim_state = ""
			hero._play(hero._attack, 0.05, 1.5)
			return true
		"shield":
			var amt = float(hero.ability_value(slot, "shield")) + hero.max_hp * float(a.get("hp_ratio", 0.0))
			var dur := float(a.duration)
			hero.add_shield(amt, dur)
			if bool(a.get("shock", false)):
				hero.buffs["charged"] = {"t": dur, "stun": float(a.get("shock_stun", 0.8)), "icd": {}}
				g.fx.charge_field(hero, dur, Color(0.45, 0.75, 1.0))
			else:
				g.fx.shield_bubble(hero, dur, col)
			return true
		"turret_lock":
			# Second press drops the brace early.
			if hero.buffs.has("turret_mode"):
				hero.buffs.erase("turret_mode")
				hero.root_t = 0.0
				for n in hero.get_meta("brace_fx", []):
					if is_instance_valid(n):
						n.queue_free()
				hero.remove_meta("brace_fx")
				if g.get("sfx"):
					g.sfx.at("steam", hero.global_position, -4.0, 0.9)
				return true
			# Brace into the ground: rooted, but a big multiplier on everything dealt.
			var dur := float(a.get("duration", 6.0))
			hero.buffs["turret_mode"] = {"t": dur, "amp": float(hero.ability_value(slot, "amp", 1.5))}
			hero.apply_root(dur)
			hero.cds["Q"] = 0.0
			hero.set_meta("hold_cd", true)
			g.fx.turret_brace(hero, dur, col)
			if g.get("sfx"):
				g.sfx.at("latch", hero.global_position, -2.0, 0.7)
				g.sfx.at("steam", hero.global_position, -4.0, 0.6)
			return true
		"nova":
			var rad := float(a.radius)
			var dmg_v := dmg(hero, slot)
			var dtype := Unit.DmgType.MAGIC if a.has("ap_ratio") else Unit.DmgType.PHYSICAL
			for o in g.enemies_near(hero, hero.global_position, rad):
				g.deal_damage(hero, o, dmg_v, dtype, true)
				if a.has("stun") and o.kind != Unit.Kind.STRUCTURE:
					o.apply_stun(float(hero.ability_value(slot, "stun", 0.8)))
				elif a.has("snare") and o.kind != Unit.Kind.STRUCTURE:
					o.apply_snare(a.snare, float(a.get("snare_step", 1.0)))
				elif float(a.get("slow", 0.0)) > 0:
					o.apply_slow(float(a.slow), float(a.slow_time))
			if bool(a.get("emp", false)):
				g.fx.emp_pulse(hero.global_position, rad, col)
			else:
				g.fx.shockwave(hero.global_position, rad, col)
			if hero.spec.get("hammer", false):
				hero.set_meta("swing_t0", g.time)
				g.fx.debris_burst(hero.global_position, rad, 26)
			hero._anim_state = ""
			hero._play("Punch" if hero.hero_id == "vanguard" else "SwordSlash", 0.05, 1.4)
			return true
		"haste":
			hero.buffs["haste"] = {"t": float(a.duration), "move": float(hero.ability_value(slot, "move")), "as_bonus": float(hero.ability_value(slot, "as_bonus"))}
			hero.recompute()
			g.fx.haste(hero, float(a.duration), col)
			return true
		"empower":
			# Attack reset: the swing timer clears and the next strike carries the bonus.
			hero.buffs["empower"] = {"t": float(a.duration), "bonus": dmg(hero, slot)}
			hero.attack_cd = 0.0
			hero.windup = -1.0
			hero._anim_state = ""
			g.fx.haste(hero, 0.6, Color(1.0, 0.55, 0.15))
			return true
		"blade_storm":
			var rad := float(a.radius)
			var pool: Array = []
			for o in g.enemies_near(hero, hero.global_position, rad):
				if o.kind != Unit.Kind.STRUCTURE and hero.can_target(o):
					pool.append(o)
			if pool.is_empty() or hero.root_t > 0.0:
				return false
			# Visit order: always the nearest remaining enemy to the previous one.
			var queue: Array = []
			var at: Vector3 = hero.global_position
			while not pool.is_empty():
				var best = pool[0]
				for o in pool:
					if at.distance_squared_to(o.global_position) < at.distance_squared_to(best.global_position):
						best = o
				pool.erase(best)
				queue.append(best)
				at = best.global_position
			g.fx.shockwave(hero.global_position, rad, col)
			_storm_next(hero, queue, dmg(hero, slot))
			return true
		"aid":
			# Friend or foe, whichever is under the cursor; with neither, it tops up the caster.
			var t = unit
			if t == null or not is_instance_valid(t) or not t.alive or t.kind == Unit.Kind.STRUCTURE:
				t = null
				var best := 3.5
				for o in g.nearby_units(point, 6.0):
					if not o.alive or o.kind == Unit.Kind.STRUCTURE or (o.team != hero.team and not hero.can_target(o)):
						continue
					var d := Vector2(o.global_position.x - point.x, o.global_position.z - point.z).length()
					if o != hero and d < best:
						best = d
						t = o
			if t == null:
				t = hero
			if t != hero and hero.dist_to(t) > float(a.range) + t.radius:
				return false
			var friend: bool = t.team == hero.team
			var tint := Color(0.5, 1.0, 0.6) if friend else Color(0.45, 0.7, 1.0)
			if t != hero:
				g.fx.beam_line(hero.global_position + Vector3(0, hero.height * 0.8, 0), t.global_position + Vector3(0, t.height * 0.6, 0), tint, 0.14, 0.35)
				hero.facing = atan2(t.global_position.x - hero.global_position.x, t.global_position.z - hero.global_position.z)
			if friend:
				g.heal(hero, t, float(hero.ability_value(slot, "heal", 55.0)) + hero.ap * float(a.get("ap_ratio", 0.0)))
				if t.kind == Unit.Kind.HERO:
					t.buffs["tonic_haste"] = {"t": float(a.move_time), "move": float(hero.ability_value(slot, "move", 0.2))}
					t.recompute()
					g.fx.haste(t, float(a.move_time), tint)
				g.fx.heal_bloom(t, tint)
			else:
				if not g.net.is_client():
					t.apply_slow(float(hero.ability_value(slot, "slow", 0.3)), float(a.slow_time))
				g.fx.frost_hit(t.global_position + Vector3(0, 1.0, 0))
			hero._anim_state = ""
			hero._play(hero._attack, 0.05, 1.4)
			return true
		"ally_shield":
			var t = unit
			if t == null or not is_instance_valid(t) or t.team != hero.team or not t.alive or t.kind == Unit.Kind.STRUCTURE:
				t = g.best_ally_near(hero, point, float(a.range))
			if t == null:
				t = hero
			if t != hero and hero.dist_to(t) > float(a.range) + t.radius:
				return false
			var dur := float(a.duration)
			t.add_shield(float(hero.ability_value(slot, "shield", 80.0)) + hero.ap * float(a.get("ap_ratio", 0.0)), dur)
			if t != hero:
				g.fx.beam_line(hero.global_position + Vector3(0, hero.height * 0.8, 0), t.global_position + Vector3(0, t.height * 0.6, 0), col, 0.14, 0.35)
			g.fx.shield_bubble(t, dur, col)
			return true
		"wall":
			var to := _clamp_point(hero, point, float(a.range))
			var aim := _dir(hero, to)
			g.add_wall(hero, Vector3(to.x, 0, to.z), Vector3(-aim.z, 0, aim.x), float(hero.ability_value(slot, "length", 13.0)), float(hero.ability_value(slot, "duration", 4.0)))
			hero._anim_state = ""
			hero._play(hero._attack, 0.05, 1.0)
			return true
		"launch":
			if hero.global_position.y > 1.0 or hero.dash != null:
				return false
			hero.launch_t = float(a.get("duration", 0.7))
			hero.launch_dur = hero.launch_t
			hero.launch_h = float(a.get("height", 6.0))
			hero.stop()
			if g.get("sfx"):
				g.sfx.at("rocket", hero.global_position, -2.0, 0.8)
			return true
		"grapple":
			var to := _clamp_point(hero, point, float(a.range))
			to = _stop_at_wall(g, hero.global_position, to)
			if Vector2(to.x - hero.global_position.x, to.z - hero.global_position.z).length() < 2.0:
				return false
			g.fx.beam_line(hero.global_position + Vector3(0, 1.6, 0), to + Vector3(0, 0.5, 0), Color(0.75, 0.6, 0.35), 0.08, 0.5)
			if g.get("sfx"):
				g.sfx.at("clang", hero.global_position, -4.0, 1.3)
			hero.start_dash(to, 0.4, 3.4)
			return true
		"blink":
			var to := _clamp_point(hero, point, float(a.range))
			to = _stop_at_wall(g, hero.global_position, to)
			g.fx.blink(hero.global_position, col)
			hero.global_position = Vector3(to.x, 0, to.z)
			hero.stop()
			g.fx.blink(hero.global_position, col)
			return true
		"leap_slam":
			var to := _clamp_point(hero, point, float(a.range))
			to = _stop_at_wall(g, hero.global_position, to)
			var rad := float(a.radius)
			var dmg_v := dmg(hero, slot)
			var stun := float(hero.ability_value(slot, "stun", 1.0))
			g.fx.telegraph(to, rad, 0.9, col)
			var on_land := func(h):
				for o in g.enemies_near(h, h.global_position, rad):
					g.deal_damage(h, o, dmg_v, Unit.DmgType.PHYSICAL, true)
					o.apply_stun(stun)
				g.fx.explosion(h.global_position, rad * 0.7, col)
				g.fx.shockwave(h.global_position, rad, col)
				g.shake(0.6)
			hero.start_dash(to, 0.9, 9.0, on_land)
			return true
		"execute":
			var t = unit
			if t == null or not hero.can_target(t) or hero.dist_to(t) > float(a.range) + 1.5:
				t = g.best_target_near(hero, point, float(a.range) + 1.5, true)
			if t == null:
				return false
			var dmg_v = dmg(hero, slot) * (1.0 + float(a.missing_hp_ratio) * (1.0 - t.hp / t.max_hp) * 3.0)
			var behind: Vector3 = t.global_position + (t.global_position - hero.global_position).normalized() * 1.5
			g.fx.blink(hero.global_position, col)
			behind = _stop_at_wall(g, hero.global_position, Vector3(behind.x, 0, behind.z))
			hero.global_position = Vector3(behind.x, 0, behind.z)
			hero.facing = atan2(t.global_position.x - hero.global_position.x, t.global_position.z - hero.global_position.z)
			g.fx.slash(t.global_position, col)
			g.deal_damage(hero, t, dmg_v, Unit.DmgType.TRUE, true)
			if not t.alive and t.kind == Unit.Kind.HERO:
				hero.set_meta("execute_reset", true)
			hero.order_attack(t if t.alive else null)
			return true
		"barrage":
			var to := _clamp_point(hero, point, float(a.range))
			g.artillery_barrage(hero, to, float(a.radius), int(a.shells), dmg(hero, slot), float(a.delay))
			hero._anim_state = ""
			hero._play(hero._attack, 0.05, 1.2)
			return true
		"field":
			var to := _clamp_point(hero, point, float(a.range))
			g.emp_field(hero, to, float(hero.ability_value(slot, "radius", 6.0)), float(hero.ability_value(slot, "duration", 3.0)), dmg(hero, slot), float(hero.ability_value(slot, "slow", 0.0)))
			return true
		"chain":
			var t = unit
			if t == null or not hero.can_target(t) or hero.dist_to(t) > float(a.range):
				t = g.best_target_near(hero, point, float(a.range), false)
			if t == null:
				return false
			g.chain_lightning(hero, t, dmg(hero, slot), int(a.bounces), float(a.bounce_range))
			hero._anim_state = ""
			hero._play(hero._attack, 0.05, 1.2)
			return true
		# --- Deadeye ---------------------------------------------------------------------------
		"snipe":
			var dir := _dir(hero, point)
			g.hazards.snipe(hero, dir, float(a.range), float(a.width), dmg(hero, slot), float(a.charge), float(hero.ability_value(slot, "dist_bonus", 0.0)))
			return true
		"oil":
			var to := _clamp_point(hero, point, float(a.range))
			var burn := dmg(hero, slot)
			g.hazards.oil(hero, to, float(hero.ability_value(slot, "radius", 5.0)), float(a.duration), float(hero.ability_value(slot, "stun", 0.8)), float(a.slow), burn)
			return true
		"anchor_blink":
			var to := _clamp_point(hero, point, float(a.range))
			to = _stop_at_wall(g, hero.global_position, to)
			var from: Vector3 = hero.global_position
			hero.recast[slot] = {"t": float(a.window), "pos": from, "beacon": g.hazards.anchor_beacon(hero, from, float(a.window))}
			g.fx.blink(from, col)
			hero.global_position = Vector3(to.x, 0, to.z)
			hero.stop()
			g.fx.blink(hero.global_position, col)
			return true
		"ward_warp":
			# Warp Slam: vanish and crash down on one of the team's wards (nearest to the cursor).
			var wp = g.wards.warp_target(hero, point, float(a.get("pick", 14.0)))
			if wp == null:
				if hero == g.player and g.get("hud"):
					g.hud.toast("No ward there: place a ward and aim near it")
				return false
			var land := Vector3(wp.x, 0, wp.y)
			var rad := float(hero.ability_value(slot, "radius", 6.0))
			var dmg_v := dmg(hero, slot)
			var stun := float(hero.ability_value(slot, "stun", 1.0))
			var from: Vector3 = hero.global_position
			var snap := NavigationServer3D.map_get_closest_point(g.get_world_3d().navigation_map, land)
			land = Vector3(snap.x, 0, snap.z)
			g.fx.blink(from, col)
			g.sfx.at("charge", from, -2.0, 0.7)
			hero.stop()
			hero.global_position = land
			hero.net_pos = land
			g.fx.blink(land, col)
			g.fx.telegraph(land, rad, 0.75, col)
			hero.apply_knockup(0.75, 10.0)   # drops out of the sky onto the ward
			var hw := weakref(hero)
			g.get_tree().create_timer(0.75).timeout.connect(func():
				var h = hw.get_ref()
				if h == null or not is_instance_valid(h) or not h.alive:
					return
				for o in g.enemies_near(h, land, rad):
					g.deal_damage(h, o, dmg_v, Unit.DmgType.PHYSICAL, true)
					if o.kind != Unit.Kind.STRUCTURE:
						o.apply_stun(stun)
				g.fx.explosion(land, rad * 0.7, col)
				g.fx.shockwave(land, rad, col)
				g.sfx.at("clang", land, 2.0, 0.6)
				g.sfx.at("explode", land, -2.0, 0.8)
				g.shake(0.7))
			return true
		"voltaic":
			var dur := float(hero.ability_value(slot, "duration", 4.0))
			var zap: float = float(hero.ability_value(slot, "zap", 60.0)) + hero.ad * float(a.get("ad_ratio", 0.0))
			hero.buffs["voltaic"] = {"t": dur, "reduce": float(hero.ability_value(slot, "reduce", 0.5)), "zap": zap, "icd": {}}
			g.hazards.voltaic_shell(hero, dur)
			return true
		# --- Hound -----------------------------------------------------------------------------
		"hook":
			var dir := _dir(hero, point)
			g.hazards.hook(hero, dir, float(a.range), float(a.width), float(a.speed), dmg(hero, slot), float(a.get("stun", 0.3)))
			hero._anim_state = ""
			hero._play(hero._attack, 0.05, 1.5)
			return true
		"jammer":
			var to := _clamp_point(hero, point, float(a.range))
			g.hazards.jammer(hero, to, float(a.radius), float(hero.ability_value(slot, "silence", 1.5)), dmg(hero, slot))
			return true
		"clamps":
			hero.slows.clear()
			hero.buffs["clamps"] = {"t": float(a.duration), "move": float(hero.ability_value(slot, "move", 0.3))}
			hero.recompute()
			g.fx.haste(hero, float(a.duration), Color(0.75, 0.85, 1.0))
			return true
		"breach":
			var t = unit
			if t == null or not hero.can_target(t) or hero.dist_to(t) > float(a.range) + 1.5:
				t = g.best_target_near(hero, point, float(a.range) + 1.5, true)
			if t == null:
				return false
			g.hazards.breach(hero, t, dmg(hero, slot), float(a.stun), float(a.strip_bonus), float(a.insulate))
			return true
		"mend":
			var t = unit
			if t == null or not is_instance_valid(t) or t.team != hero.team or not t.alive:
				t = g.best_ally_near(hero, point, float(a.range))
			if t == null:
				t = hero
			if t != hero and hero.dist_to(t) > float(a.range) + 2.0:
				return false
			var amt: float = float(hero.ability_value(slot, "heal", 80.0)) + hero.ap * float(a.get("ap_ratio", 0.0))
			g.heal(hero, t, amt)
			var green := Color(0.5, 1.0, 0.6)
			if t != hero:
				g.fx.beam_line(hero.global_position + Vector3(0, hero.height * 0.6, 0), t.global_position + Vector3(0, t.height * 0.6, 0), green, 0.14, 0.4)
			g.fx.heal_bloom(t, green)
			return true
		"mend_field":
			var to := _clamp_point(hero, point, float(a.range))
			g.mend_field(hero, to, float(hero.ability_value(slot, "radius", 6.0)), float(a.duration), float(hero.ability_value(slot, "heal", 20.0)) + hero.ap * float(a.get("ap_ratio", 0.0)))
			return true
		"panacea":
			var to2 := _clamp_point(hero, point, float(a.range))
			var rad := float(a.radius)
			var burst: float = float(hero.ability_value(slot, "heal", 200.0)) + hero.ap * float(a.get("ap_ratio", 0.0))
			g.fx.shockwave(to2, rad, Color(0.6, 1.0, 0.7))
			g.fx.telegraph(to2, rad, 1.2, Color(0.5, 1.0, 0.65))
			for o in g.nearby_units(to2, rad + 3.0):
				if o.team == hero.team and o.alive and o.targetable() and o.kind != Unit.Kind.STRUCTURE:
					if Vector2(o.global_position.x - to2.x, o.global_position.z - to2.z).length() <= rad + o.radius:
						g.heal(hero, o, burst)
			return true
		"gravity":
			var radg := float(hero.ability_value(slot, "radius", 10.0))
			var hold: float = float(hero.ability_value(slot, "root", 2.0))
			var dmg_v := dmg(hero, slot)
			g.fx.shockwave(hero.global_position, radg, col)
			g.fx.gravity_well(hero.global_position, radg, col, 0.9)
			if g.get("sfx"):
				g.sfx.at("clang", hero.global_position, 1.0, 0.55)
				g.sfx.at("field", hero.global_position, -2.0, 0.5)
			for o in g.enemies_near(hero, hero.global_position, radg):
				if o.kind == Unit.Kind.STRUCTURE or o.kind == Unit.Kind.CAMP:
					continue
				var away: Vector3 = o.global_position - hero.global_position
				away.y = 0
				if away.length() < 0.4:
					away = Vector3(1, 0, 0)
				var dest: Vector3 = hero.global_position + away.normalized() * (hero.radius + o.radius + 0.7)
				g.deal_damage(hero, o, dmg_v, Unit.DmgType.MAGIC, true)
				o.apply_root(0.5)
				if o.kind == Unit.Kind.HERO:
					o.start_dash(dest, 0.4, 2.0, func(h): h.apply_root(hold), null, true)
				else:
					var tw: Tween = o.create_tween()
					tw.tween_property(o, "global_position", dest, 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
					tw.tween_callback(func():
						if is_instance_valid(o):
							o.apply_root(hold))
			hero._anim_state = ""
			hero._play("Punch", 0.05, 1.2)
			return true
		"icebeam":
			# Frost Ray: a straight beam that burns for `duration`, hurting and slowing everything on the line.
			var dir := _dir(hero, point)
			var reach := float(a.range)
			var half_w := float(a.get("width", 2.0)) * 0.5
			var dur := float(a.get("duration", 1.0))
			var ticks := maxi(1, int(a.get("ticks", 6)))
			var per_tick := dmg(hero, slot) / float(ticks)
			var slow := float(hero.ability_value(slot, "slow", 0.4))
			var slow_t := float(a.get("slow_time", 1.5))
			g.fx.ice_ray(hero, dir, reach, dur)
			for i in ticks:
				g.get_tree().create_timer(dur * float(i) / float(ticks) + 0.05).timeout.connect(func():
					if not is_instance_valid(hero) or not hero.alive:
						return
					for o in g.enemies_near(hero, hero.global_position, reach + 2.0):
						if not is_instance_valid(o) or not o.alive:
							continue
						var rel: Vector3 = o.global_position - hero.global_position
						rel.y = 0
						var along := rel.dot(dir)
						if along < 0.0 or along > reach + o.radius:
							continue
						if absf(rel.cross(dir).y) > half_w + o.radius:
							continue
						g.deal_damage(hero, o, per_tick, Unit.DmgType.MAGIC, true)
						o.apply_slow(slow, slow_t)
						if i % 2 == 0:
							g.fx.frost_hit(o.global_position + Vector3(0, 1.0, 0)))
			hero._anim_state = ""
			hero._play(hero._attack, 0.05, 1.3)
			return true
		"gatling":
			# Gatling Sweep: spin the barrels up, then hose a stream of rounds down the line. Each round
			# is a real projectile that stops on the first enemy; a little wobble sprays the lane.
			var dir := _dir(hero, point)
			var n := int(hero.ability_value(slot, "bullets", 14))
			var spin := float(a.get("spinup", 0.35))
			var dur := float(a.get("duration", 1.3))
			var per := dmg(hero, slot)
			var spread := float(a.get("spread", 0.1))
			var rng := float(a.range)
			var w := float(a.get("width", 1.1))
			hero.apply_slow(0.4, spin + dur)
			hero.facing = atan2(dir.x, dir.z)
			g.fx.gatling_spinup(hero, spin, dur)
			for i in n:
				var t := spin + dur * float(i) / float(n)
				g.get_tree().create_timer(t).timeout.connect(func():
					if not is_instance_valid(hero) or not hero.alive:
						return
					var wob := sin(float(i) * 1.9) * spread * 0.6 + (fmod(float(i) * 0.618, 1.0) - 0.5) * spread
					var d2 := dir.rotated(Vector3.UP, wob)
					var pr = g.spawn_skillshot(hero, d2, rng, w, 105.0, per, false, 0.0, Unit.DmgType.PHYSICAL)
					if pr != null:
						pr.global_position += Vector3(0, -0.35, 0) + d2.cross(Vector3.UP) * 0.55
						g.fx.gatling_streak(pr.global_position, d2, rng, i)
					g.fx.shell_casing(hero, d2)
					if i % 2 == 0:
						hero._play(hero._attack, 0.02, 2.4)
					if hero == g.player:
						g.shake(0.05))
			hero._anim_state = ""
			return true
		"cluster":
			var to := _clamp_point(hero, point, float(a.range))
			g.cluster_bomb(hero, hero.global_position + Vector3(0, 2.6, 0), to, float(a.radius), int(hero.ability_value(slot, "bomblets", 8)), dmg(hero, slot), float(a.get("blast", 2.2)), float(a.get("slow", 0.0)), float(a.get("slow_time", 0.0)))
			hero._anim_state = ""
			hero._play(hero._attack, 0.05, 1.3)
			return true
		"airstrike":
			var dir := _dir(hero, point)
			g.airstrike(hero, hero.global_position, dir, float(a.range), int(a.get("guns", 3)), float(a.get("rate", 0.07)), float(a.get("radius", 6.5)), dmg(hero, slot), float(a.get("blast", 1.7)))
			return true
		"turret":
			var to := _clamp_point(hero, point, float(a.range))
			# Several turrets per cast (2 early, 3 at max rank), fanned out sideways around the point.
			var n := int(hero.ability_value(slot, "count", 1))
			var side := Vector3(-cos(hero.facing), 0, sin(hero.facing))
			side = Vector3(-_dir(hero, to).z, 0, _dir(hero, to).x)
			for ti in n:
				var off := (float(ti) - float(n - 1) * 0.5) * 3.4
				var tp := to + side * off
				var snap := NavigationServer3D.map_get_closest_point(g.get_world_3d().navigation_map, tp)
				if Vector2(snap.x - tp.x, snap.z - tp.z).length() < 1.6:
					tp = Vector3(snap.x, 0, snap.z)
				else:
					tp = to
				g.deploy_turret(hero, tp, bool(a.get("big", false)), float(hero.ability_value(slot, "duration", 8.0)), dmg(hero, slot), float(a.get("rate", 0.6)), float(a.get("reach", 12.0)), float(a.get("splash", 0.0)), int(a.get("max", 1)), float(hero.ability_value(slot, "hp", 300.0)))
			hero._anim_state = ""
			hero._play(hero._attack, 0.05, 1.2)
			return true
		"pendulum":
			# Balance Wheel: a spinning brass wheel flies out to full range and swings back to Chrono,
			# cutting each enemy once on the way out and once on the way back.
			var dir := _dir(hero, point)
			var rng := float(a.range)
			var w := float(a.get("width", 2.6))
			var spd := float(a.get("speed", 30.0))
			var dmg_v := dmg(hero, slot)
			var wheel: Node3D = g.fx.make_balance_wheel(hero.global_position + Vector3(0, 1.8, 0), col)
			var st := {"out": {}, "back": {}, "w": wheel}
			var origin: Vector3 = hero.global_position
			var t_out := rng / spd
			var tw: Tween = g.create_tween()
			var step := func(t: float, leg: String):
				if not is_instance_valid(st.w):
					return
				var wh: Node3D = st.w
				var home: Vector3 = hero.global_position if is_instance_valid(hero) else origin
				var far := origin + dir * rng
				var pos: Vector3 = origin.lerp(far, ease(t, -1.6)) if leg == "out" else far.lerp(home, ease(t, 1.6))
				wh.global_position = Vector3(pos.x, 1.8, pos.z)
				if not is_instance_valid(hero):
					return
				var hit: Dictionary = st[leg]
				for o in g.enemies_near(hero, wh.global_position, w):
					if hit.has(o):
						continue
					hit[o] = true
					g.deal_damage(hero, o, dmg_v, Unit.DmgType.MAGIC, true)
					g.fx.slash(o.global_position + Vector3(0, o.height * 0.4, 0), Color(1.0, 0.8, 0.35))
			tw.tween_method(func(t): step.call(t, "out"), 0.0, 1.0, t_out)
			tw.tween_interval(0.08)
			tw.tween_method(func(t): step.call(t, "back"), 0.0, 1.0, t_out * 0.9)
			tw.tween_callback(func():
				if is_instance_valid(st.w):
					g.fx.blink(st.w.global_position, Color(1.0, 0.8, 0.35))
					st.w.queue_free())
			hero._anim_state = ""
			hero._play(hero._attack, 0.05, 1.5)
			return true
		"rewind":
			# Rewind: snap back to where Chrono stood `window` seconds ago, shed slows and stuns, and
			# get back part of the health lost since then.
			var hist: Array = hero.get_meta("rewind_hist", [])
			if hist.is_empty():
				return false
			var window := float(a.get("window", 3.0))
			var now := Time.get_ticks_msec() / 1000.0
			var pick: Dictionary = hist[0]
			for e in hist:
				if now - float(e.t) <= window:
					pick = e
					break
			var from: Vector3 = hero.global_position
			var to: Vector3 = pick.pos
			to = _stop_at_wall(g, from, to)
			g.fx.rewind_trail(hero, hist, pick, col)
			hero.dash = null
			hero.global_position = Vector3(to.x, from.y, to.z)
			hero.stop()
			hero.slows.clear()
			hero.stun_t = 0.0
			var lost: float = float(pick.hp) - float(hero.hp)
			if lost > 0.0:
				g.heal(hero, hero, lost * float(hero.ability_value(slot, "restore", 0.5)))
			hero.set_meta("rewind_hist", [])
			return true
		"timestop":
			var to := _clamp_point(hero, point, float(a.range))
			g.time_stop(hero, to, float(hero.ability_value(slot, "radius", 7.0)), float(a.get("delay", 0.7)), float(hero.ability_value(slot, "stun", 1.5)), dmg(hero, slot))
			hero._anim_state = ""
			hero._play(hero._attack, 0.05, 1.0)
			return true
		"iceberg":
			# Glacier Drift: a huge slow chunk of ice. It shatters at the target point, or the moment it
			# touches an enemy hero, flash-freezing everything in a big circle.
			var to := _clamp_point(hero, point, float(a.range))
			var from: Vector3 = hero.global_position
			var flat := Vector3(to.x - from.x, 0, to.z - from.z)
			var dist := maxf(flat.length(), 3.0)
			var dir2 := flat.normalized() if flat.length() > 0.1 else Vector3(sin(hero.facing), 0, cos(hero.facing))
			var dest := from + dir2 * dist
			var speed := float(a.get("speed", 9.0))
			var rad := float(a.radius)
			var freeze := float(hero.ability_value(slot, "freeze", 2.0))
			var dmg_r := dmg(hero, slot)
			var berg: Node3D = g.fx.make_iceberg(from + dir2 * 2.0 + Vector3(0, 0, 0))
			g.fx.telegraph(dest, rad, dist / speed + 0.3, Color(0.5, 0.85, 1.0))
			var state := {"done": false, "berg": berg}
			var shatter := func(at: Vector3):
				if state.done:
					return
				state.done = true
				if is_instance_valid(state.berg):
					state.berg.queue_free()
				g.fx.iceberg_burst(at, rad)
				if not is_instance_valid(hero):
					return
				for o in g.enemies_near(hero, at, rad):
					if not is_instance_valid(o) or not o.alive or o.kind == Unit.Kind.STRUCTURE:
						continue
					g.deal_damage(hero, o, dmg_r, Unit.DmgType.MAGIC, true)
					o.apply_stun(freeze)
					o.apply_slow(0.5, freeze + 1.0)
					g.fx.ice_block(o, freeze)
			var tw: Tween = g.create_tween()
			tw.tween_method(func(t: float):
				if state.done or not is_instance_valid(state.berg):
					return
				var bg: Node3D = state.berg
				var pos := from + dir2 * (2.0 + (dist - 2.0) * t)
				bg.global_position = Vector3(pos.x, 0, pos.z)
				bg.rotation.y += 0.01
				if t > 0.08 and is_instance_valid(hero):
					for o in g.enemies_near(hero, bg.global_position, 2.6):
						if o.kind == Unit.Kind.HERO:
							shatter.call(bg.global_position)
							return,
				0.0, 1.0, maxf(0.3, (dist - 2.0) / speed))
			tw.tween_callback(func(): shatter.call(dest))
			if g.get("sfx"):
				g.sfx.at("steam", from, 1.0, 0.5)
			hero._anim_state = ""
			hero._play(hero._attack, 0.05, 1.0)
			return true
		"cone":
			# Flamethrower: a jet that keeps burning for `duration` seconds, hurting everything in a
			# narrow cone each tick. The direction is fixed at the cast; the nozzle follows Bellows.
			var dir := _dir(hero, point)
			var reach := float(a.range)
			var half: float = deg_to_rad(float(a.get("angle", 40.0))) * 0.5
			var dur := float(a.get("duration", 1.2))
			var ticks := maxi(1, int(a.get("ticks", 8)))
			var per_tick := dmg(hero, slot) / float(ticks)
			var slow := float(a.get("slow", 0.0))
			var slow_t := float(a.get("slow_time", 0.0))
			g.fx.flame_jet(hero, dir, reach, dur)
			if g.get("sfx"):
				g.sfx.at("steam", hero.global_position, -1.0, 0.6)
			for i in ticks:
				g.get_tree().create_timer(dur * float(i) / float(ticks) + 0.05).timeout.connect(func():
					if not is_instance_valid(hero) or not hero.alive:
						return
					for o in g.enemies_near(hero, hero.global_position, reach + 2.0):
						if not is_instance_valid(o) or not o.alive:
							continue
						var rel: Vector3 = o.global_position - hero.global_position
						rel.y = 0
						if rel.length() > reach + o.radius or rel.length() < 0.1:
							continue
						if dir.angle_to(rel.normalized()) <= half:
							g.deal_damage(hero, o, per_tick, Unit.DmgType.MAGIC, true)
							o.apply_slow(slow, slow_t)
							if i % 3 == 0:
								g.fx.explosion(o.global_position + Vector3(0, 1.0, 0), 0.5, Color(1.0, 0.45, 0.15)))
			hero._anim_state = ""
			hero._play(hero._attack, 0.05, 1.3)
			return true
	return false


## One leg of Thousand Cuts: dash to the next living target, cut it, then carry on.
static func _storm_next(hero, queue: Array, dmg_v: float) -> void:
	while not queue.is_empty() and (not is_instance_valid(queue[0]) or not queue[0].alive):
		queue.pop_front()
	if queue.is_empty():
		return
	var at: Vector3 = queue[0].global_position
	var back: Vector3 = hero.global_position - at
	back.y = 0
	back = back.normalized() if back.length() > 0.1 else Vector3(1, 0, 0)
	var cut := func(h):
		var t = queue.pop_front()
		if is_instance_valid(t) and t.alive:
			var d: Vector3 = t.global_position - h.global_position
			if Vector2(d.x, d.z).length() > 0.1:
				h.facing = atan2(d.x, d.z)
			var g = h.game
			g.fx.slash(t.global_position + Vector3(0, t.height * 0.4, 0), Color(1.0, 0.55, 0.15))
			if g.get("sfx"):
				g.sfx.at("blade", t.global_position, -3.0, 1.2)
			g.deal_damage(h, t, dmg_v, Unit.DmgType.PHYSICAL, true)
			if not t.alive and t.kind == Unit.Kind.HERO:
				h.cds["R"] = 0.0
		_storm_next(h, queue, dmg_v)
	hero.start_dash(at + back * 1.6, 0.16, 0.05, cut, null, true)
	hero._anim_state = ""
	hero._play(hero._attack, 0.03, 3.0)
	hero.game.fx.thruster_trail(hero, Color(1.0, 0.55, 0.15))


## Second press of a recast ability (Phase Anchor: snap back to the beacon).
static func recast(hero, slot: String) -> void:
	var r: Dictionary = hero.recast[slot]
	hero.recast.erase(slot)
	var g = hero.game
	var col: Color = D.TEAM_COLORS[hero.team]
	g.fx.blink(hero.global_position, col)
	hero.global_position = r.pos
	hero.stop()
	g.fx.blink(hero.global_position, col)
	if r.has("beacon") and is_instance_valid(r.beacon):
		(r.beacon as Node).queue_free()
