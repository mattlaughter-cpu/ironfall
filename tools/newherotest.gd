extends SceneTree
## Headless functional test for RATTLER, TINKER and CHRONO.
## godot --headless --path . -s res://tools/newherotest.gd
## Each ability is cast at a parked enemy hero; damage, crowd control and side effects are checked.

const Unit = preload("res://scripts/unit.gd")
var main
var fails := 0
var passes := 0


func check(name: String, ok: bool, info: String = "") -> void:
	if ok:
		passes += 1
		print("PASS  ", name, "  ", info)
	else:
		fails += 1
		print("FAIL  ", name, "  ", info)


func wait(t: float) -> void:
	await create_timer(t).timeout


func park(h, pos: Vector3) -> void:
	h.bot = null
	h.stop()
	h.global_position = pos
	h.hp = h.max_hp
	h.dash = null
	h.slows.clear()
	h.stun_t = 0.0


func setup(hero_id: String):
	if main:
		main.queue_free()
		await process_frame
	var packed: PackedScene = load("res://scenes/main.tscn")
	main = packed.instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	main.start_match(hero_id)
	await wait(0.4)
	var p = main.player
	for s in ["Q", "W", "E", "R"]:
		p.ranks[s] = 1
	p.energy = 9999.0
	p.max_energy = 9999.0
	var e = null
	for h in main.heroes:
		if h.team != p.team:
			e = h
			break
	for h in main.heroes:
		if h != p and h != e:
			park(h, Vector3(-200, 0, -200) if h.team == p.team else Vector3(200, 0, 200))
	for u in main.units:
		if u.kind == Unit.Kind.MINION:
			u.alive = false
			u.visible = false
	# Out in the jungle-free mid lane, away from towers.
	park(p, Vector3(-10, 0, 10))
	park(e, Vector3(-10, 0, 10) + Vector3(1, 0, -1).normalized() * 9.0)
	e.armor = 0.0
	e.max_hp = 99999.0
	e.hp = 99999.0
	p.bot = null
	return [p, e]


func cast_and_measure(p, e, slot: String, settle: float) -> float:
	e.hp = e.max_hp
	p.cds[slot] = 0.0
	var ok: bool = p.cast(slot, e.global_position, e)
	if not ok:
		return -1.0
	await wait(settle)
	return e.max_hp - e.hp


func _init() -> void:
	# --- RATTLER ---------------------------------------------------------------------------------
	var pe = await setup("rattler")
	var p = pe[0]
	var e = pe[1]
	var d := await cast_and_measure(p, e, "Q", 2.2)
	check("rattler Q gatling hits several times", d > 60.0, "dmg %.0f" % d)
	var slowed: bool = false
	d = await cast_and_measure(p, e, "W", 0.2)
	# cluster: wait for bomblets, sampling the slow
	for i in 20:
		await wait(0.1)
		if not e.slows.is_empty():
			slowed = true
	d = e.max_hp - e.hp
	check("rattler W cluster bomb damages", d > 30.0, "dmg %.0f" % d)
	check("rattler W cluster bomb slows", slowed)
	park(e, p.global_position + Vector3(1, 0, -1).normalized() * 14.0)
	e.max_hp = 99999.0
	d = await cast_and_measure(p, e, "R", 6.0)
	check("rattler R carpet bomb damages along the line", d > 60.0, "dmg %.0f" % d)
	var as0: float = p.attack_speed
	p.cast("E", p.global_position)
	await wait(0.1)
	check("rattler E hot barrels raises attack speed", p.attack_speed > as0, "%.2f -> %.2f" % [as0, p.attack_speed])

	# --- TINKER ----------------------------------------------------------------------------------
	pe = await setup("tinker")
	p = pe[0]
	e = pe[1]
	d = await cast_and_measure(p, e, "Q", 0.8)
	check("tinker Q rivet hits", d > 40.0, "dmg %.0f" % d)
	d = await cast_and_measure(p, e, "W", 4.0)
	var turrets: Array = (p.get_meta("turrets", []) as Array).filter(func(x): return is_instance_valid(x))
	check("tinker W turret exists", turrets.size() == 1, "n=%d" % turrets.size())
	check("tinker W turret shoots", d > 60.0, "dmg %.0f in 4s" % d)
	p.cds["W"] = 0.0
	p.cast("W", e.global_position, e)
	p.cds["W"] = 0.0
	p.cast("W", e.global_position, e)
	await wait(0.2)
	turrets = (p.get_meta("turrets", []) as Array).filter(func(x): return is_instance_valid(x) and not x.is_queued_for_deletion())
	check("tinker W keeps at most two turrets", turrets.size() == 2, "n=%d" % turrets.size())
	d = await cast_and_measure(p, e, "R", 5.0)
	check("tinker R big bertha shells", d > 100.0, "dmg %.0f in 5s" % d)
	p.hp = p.max_hp * 0.5
	var hp0: float = p.hp
	p.cast("E", p.global_position, p)
	await wait(0.1)
	check("tinker E patch up heals", p.hp > hp0, "%.0f -> %.0f" % [hp0, p.hp])

	# --- CHRONO ----------------------------------------------------------------------------------
	pe = await setup("chrono")
	p = pe[0]
	e = pe[1]
	d = await cast_and_measure(p, e, "Q", 1.6)
	var one: float = float(p.ability_value("Q", "dmg")) + p.ap * 0.5
	check("chrono Q balance wheel hits out and back", d > one * 1.5, "dmg %.0f (one pass %.0f)" % [d, one])
	# Rewind: walk away, take damage, rewind.
	var start: Vector3 = p.global_position
	await wait(1.0)
	p.global_position = start + Vector3(8, 0, 0)
	p.hp = p.max_hp * 0.4
	await wait(0.5)
	p.cast("W", p.global_position)
	await wait(0.1)
	check("chrono W rewind returns to the old spot", Vector2(p.global_position.x - start.x, p.global_position.z - start.z).length() < 1.5, "at %s, was %s" % [p.global_position, start])
	check("chrono W rewind restores health", p.hp > p.max_hp * 0.55, "hp %.0f / %.0f" % [p.hp, p.max_hp])
	park(e, p.global_position + Vector3(1, 0, -1).normalized() * 9.0)
	e.max_hp = 99999.0
	e.hp = e.max_hp
	p.cast("R", e.global_position, e)
	await wait(1.0)
	check("chrono R stops time (stun)", e.stun_t > 0.5, "stun_t %.2f" % e.stun_t)
	var before: float = e.hp
	await wait(1.6)
	check("chrono R damage lands when time restarts", e.hp < before - 100.0, "dmg %.0f" % (before - e.hp))
	d = await cast_and_measure(p, e, "E", 1.5)
	check("chrono E slow time damages and slows", d > 10.0 and not e.slows.is_empty(), "dmg %.0f" % d)

	print("NEW HERO TEST: %d passed, %d failed" % [passes, fails])
	quit()
