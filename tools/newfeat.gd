extends SceneTree
## Feature checks: aux items (gating, vamp, reflect), cluster knock-up (once per cast), gunship damage,
## gate shield for minions, red titanium plating. Run: godot --headless --path . -s res://tools/newfeat.gd
const D = preload("res://scripts/data.gd")
const Unit = preload("res://scripts/unit.gd")
var fails := 0


func wait(t: float) -> void:
	await create_timer(t).timeout


func check(name: String, ok: bool, extra: String = "") -> void:
	if not ok:
		fails += 1
	print("%s  %s %s" % ["PASS" if ok else "FAIL", name, extra])


func _init() -> void:
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	main.start_match("rattler")
	await wait(0.6)
	var p = main.player
	var e = null
	for h in main.heroes:
		if h.team != p.team:
			e = h
			break
	for h in main.heroes:
		if h != p and h != e:
			h.bot = null
			h.stop()
			h.global_position = Vector3(-300, 0, -300) if h.team == p.team else Vector3(300, 0, 300)
	for u in main.units:
		if u.kind == Unit.Kind.MINION:
			u.alive = false
			u.visible = false
	e.bot = null
	p.ranks["R"] = 1
	p.ranks["W"] = 1
	p.energy = 9999.0
	p.max_energy = 9999.0
	p.hp = p.max_hp
	# --- gating ---
	p.gold = 99999
	check("aux gated before any build", p.can_buy("aux_thorn") != "", p.can_buy("aux_thorn"))
	p.items.append("energy1")
	p.recompute()
	check("aux still gated by tier I", p.can_buy("aux_siphon") != "")
	p.items.erase("energy1")
	p.items.append("energy2")
	p.recompute()
	check("aux available after tier II damage part", p.can_buy("aux_siphon") == "", p.can_buy("aux_siphon"))
	check("every frame can mount aux", D.FRAMES.values().all(func(f): return "aux" in f.families))
	# --- vamp ---
	p.items.erase("energy2")
	p.items.append("melee2")
	p.items.append("aux_blood")
	p.recompute()
	p.global_position = Vector3(-14, 0, 14)
	e.global_position = Vector3(-10, 0, 10)
	p.hp = p.max_hp * 0.5
	var h0: float = p.hp
	main.deal_damage(p, e, 200.0, Unit.DmgType.PHYSICAL, true)
	check("physical vamp heals on ability damage", p.hp > h0 + 5.0, "hp %.1f -> %.1f" % [h0, p.hp])
	p.items.erase("aux_blood")
	p.items.append("aux_siphon")
	p.recompute()
	p.hp = p.max_hp * 0.5
	h0 = p.hp
	main.deal_damage(p, e, 200.0, Unit.DmgType.MAGIC, true)
	check("spell vamp heals on magic ability damage", p.hp > h0 + 5.0, "hp %.1f -> %.1f" % [h0, p.hp])
	# --- thorns ---
	p.items.erase("aux_siphon")
	p.items.append("aux_thorn")
	p.recompute()
	e.hp = e.max_hp
	var e0: float = e.hp
	main.deal_damage(e, p, 300.0, Unit.DmgType.PHYSICAL, false)
	check("plating reflects damage to the attacker", e.hp < e0 - 10.0, "enemy hp %.1f -> %.1f" % [e0, e.hp])
	p.items.erase("aux_thorn")
	p.items.erase("melee2")
	p.recompute()
	p.hp = p.max_hp
	# --- cluster knock-up ---
	e.global_position = Vector3(-4, 0, 4)
	e.hp = e.max_hp
	p.global_position = Vector3(-13, 0, 13)
	var ups := 0
	var was_up := false
	p.cast("W", e.global_position)
	var t0 := Time.get_ticks_msec()
	var t := 0.0
	while t < 3.0:
		await process_frame
		t = float(Time.get_ticks_msec() - t0) / 1000.0
		e.global_position.x = -4.0
		e.global_position.z = 4.0
		var up: bool = e.global_position.y > 0.15
		if up and not was_up:
			ups += 1
		was_up = up
	print("   cluster: enemy=%s pos=%s alive=%s targetable=%s" % [e.hero_id, str(e.global_position), str(e.alive), str(e.targetable())])
	check("cluster knocks the enemy up exactly once", ups == 1, "episodes=%d" % ups)
	check("enemy lands back on the ground", e.global_position.y < 0.05, "y=%.2f" % e.global_position.y)
	# --- gunship ---
	p.energy = 9999.0
	p.global_position = Vector3(-26, 0, 26)
	e.global_position = Vector3(-14, 0, 14)
	e.max_hp = 99999.0
	e.hp = e.max_hp
	var e1: float = e.hp
	p.cast("R", e.global_position)
	var tg := Time.get_ticks_msec()
	while Time.get_ticks_msec() - tg < 6000:
		await process_frame
		e.global_position.x = -14.0
		e.global_position.z = 14.0
	check("gunship damages enemies in the splash zone", e.hp < e1 - 20.0, "enemy hp %.0f -> %.0f" % [e1, e.hp])
	# --- gate shield ---
	var g = null
	for gg in main.gates.gates:
		if gg.lane == "top":
			g = gg
	var m = main.make_minion(p.team, "melee", "top", 1.0, g.pos + Vector3(0, 0, 0))
	g.state = "open"
	g.owner = p.team
	m.global_position = g.pos
	await wait(1.0)
	check("minion through a held gate gets a 10% shield", m.shield > 0.0 and absf(m.shield - m.max_hp * 0.1) < 1.0, "shield=%.1f max=%.1f" % [m.shield, m.max_hp])
	var m2 = main.make_minion(1 - p.team, "melee", "top", 1.0, g.pos)
	m2.global_position = g.pos
	await wait(1.0)
	check("enemy minion gets no shield", m2.shield <= 0.0)
	check("super minion damage up 10%", absf(float(D.MINIONS["super"].ad) - 68.2) < 0.01)
	check("red plating is titanium (not red)", D.TEAM_ENAMEL[1].r < D.TEAM_ENAMEL[1].b + 0.1 and D.TEAM_ENAMEL[1].r > 0.4)
	print("newfeat failures: %d" % fails)
	quit()
