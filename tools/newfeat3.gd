extends SceneTree
## Coil (chain + stunning EMP), Mantlet (turret lock amplifies and roots) and Hex.
const Unit = preload("res://scripts/unit.gd")
var fails := 0

func wait(t: float) -> void:
	var t0 := Time.get_ticks_msec()
	while float(Time.get_ticks_msec() - t0) / 1000.0 < t:
		await process_frame

func check(name: String, ok: bool, extra: String = "") -> void:
	if not ok:
		fails += 1
	print("%s  %s %s" % ["PASS" if ok else "FAIL", name, extra])

func fresh(hero_id: String) -> Array:
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	main.start_match(hero_id)
	await wait(0.5)
	var p = main.player
	var e = null
	for h in main.heroes:
		if h.team != p.team and e == null:
			e = h
	for h in main.heroes:
		h.bot = null
		if h != p and h != e:
			h.global_position = Vector3(300, 0, 300)
	for u in main.units:
		if u.kind == Unit.Kind.MINION:
			u.alive = false
	e.max_hp = 99999.0
	e.hp = 99999.0
	p.energy = 9999.0
	p.max_energy = 9999.0
	for s in ["Q", "W", "E", "R"]:
		p.ranks[s] = 5 if s != "R" else 3
	return [main, p, e]

func _init() -> void:
	var r = await fresh("coil")
	var main = r[0]
	var p = r[1]
	var e = r[2]
	p.global_position = Vector3(-20, 0, 20)
	e.global_position = Vector3(-17, 0, 17)
	e.stop()
	await wait(0.3)
	var hp0: float = e.hp
	p.cast("Q", e.global_position, e)
	await wait(0.4)
	check("coil chain lightning damages", e.hp < hp0 - 50.0, "dmg %.0f" % (hp0 - e.hp))
	e.global_position = p.global_position + Vector3(3, 0, 3)
	p.cds["W"] = 0.0
	p.cast("W", p.global_position)
	await wait(0.3)
	check("EMP pulse stuns a mech", e.stun_t > 0.4, "stun %.2f" % e.stun_t)
	main.queue_free()
	await process_frame
	r = await fresh("mantlet")
	main = r[0]
	p = r[1]
	e = r[2]
	p.global_position = Vector3(-20, 0, 20)
	e.global_position = Vector3(-14, 0, 14)
	e.stop()
	await wait(0.3)
	var base: float = e.hp
	main.deal_damage(p, e, 200.0, Unit.DmgType.MAGIC, true)
	var plain: float = base - e.hp
	p.cds["Q"] = 4.0
	p.cast("W", p.global_position)
	await wait(0.2)
	check("turret lock roots mantlet", p.root_t > 4.0, "root %.1f" % p.root_t)
	check("turret lock reloads Grav Bolt", p.cds["Q"] <= 0.0, "q cd %.2f" % p.cds["Q"])
	var mid: float = e.hp
	main.deal_damage(p, e, 200.0, Unit.DmgType.MAGIC, true)
	var boosted: float = mid - e.hp
	check("turret lock amplifies damage", boosted > plain * 1.4, "plain %.0f locked %.0f" % [plain, boosted])
	p.energy = 9999.0
	p.cast("W", p.global_position)
	await wait(0.2)
	check("pressing turret lock again releases it", not p.buffs.has("turret_mode") and p.root_t <= 0.0, "root %.2f" % p.root_t)
	main.queue_free()
	await process_frame
	r = await fresh("hex")
	main = r[0]
	p = r[1]
	e = r[2]
	p.global_position = Vector3(-20, 0, 20)
	e.global_position = Vector3(-12, 0, 12)
	e.stop()
	await wait(0.3)
	var h0: float = e.hp
	p.cast("Q", e.global_position, e)
	await wait(1.0)
	check("hex bolt damages", e.hp < h0 - 50.0, "dmg %.0f" % (h0 - e.hp))
	p.energy = 9999.0
	p.cds["W"] = 0.0
	p.cast("W", p.global_position)
	e.global_position = p.global_position + Vector3(2, 0, 2)
	await wait(0.2)
	main.deal_damage(e, p, 100.0, Unit.DmgType.PHYSICAL, false)
	check("charged field stuns the attacker", e.stun_t > 0.4, "stun %.2f" % e.stun_t)
	e.global_position = Vector3(-14, 0, 14)
	e.stun_t = 0.0
	var before: float = e.hp
	p.cds["R"] = 0.0
	p.energy = 9999.0
	var cast_r: bool = p.cast("R", e.global_position)
	check("cursed acre casts", cast_r)
	await wait(1.2)
	check("cursed acre damages enemies inside", e.hp < before - 20.0, "dmg %.0f" % (before - e.hp))
	main.queue_free()
	await process_frame
	r = await fresh("lark")
	main = r[0]
	p = r[1]
	e = r[2]
	p.global_position = Vector3(-20, 0, 20)
	e.global_position = Vector3(-30, 0, 30)
	e.stop()
	await wait(0.3)
	p.cast("W", p.global_position)
	await wait(0.3)
	check("launch hops him over shots", p.global_position.y > 3.0, "y %.1f" % p.global_position.y)
	var hp_l: float = p.hp
	var dir: Vector3 = (p.global_position - e.global_position)
	dir.y = 0.0
	main.spawn_skillshot(e, dir.normalized(), 30.0, 2.0, 40.0, 500.0, false, 0.0, Unit.DmgType.PHYSICAL, false)
	await wait(0.8)
	check("a shot passes under the hop", p.hp > hp_l - 5.0, "hp %.0f" % p.hp)
	await wait(0.6)
	check("he lands again", p.global_position.y < 0.5, "y %.2f" % p.global_position.y)
	var spot: Vector3 = p.global_position + Vector3(-12, 0, -12)
	var start: Vector3 = p.global_position
	p.energy = 9999.0
	p.cds["E"] = 0.0
	var swung: bool = p.cast("E", spot)
	check("grapple casts", swung)
	await wait(0.7)
	var traveled := Vector2(p.global_position.x - start.x, p.global_position.z - start.z).length()
	check("grapple swings him off across the ground", traveled > 6.0, "moved %.1f" % traveled)
	print("newfeat3 failures: %d" % fails)
	quit()
