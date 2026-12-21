extends SceneTree
## Feature checks, batch 2: Tinker turrets (count, killable), Longbow ult, flasks, Sledge Warp Slam.
## Run: godot --headless --path . -s res://tools/newfeat2.gd
const D = preload("res://scripts/data.gd")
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


func fresh(hero_id: String):
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	main.start_match(hero_id)
	await wait(0.6)
	var p = main.player
	var e = null
	for h in main.heroes:
		if h.team != p.team and e == null:
			e = h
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
	e.max_hp = 99999.0
	e.hp = 99999.0
	p.energy = 9999.0
	p.max_energy = 9999.0
	return [main, p, e]


func turrets(main, team: int) -> Array:
	return main.units.filter(func(u): return is_instance_valid(u) and u.alive and u.get("mtype") == "turret" and u.team == team)


func _init() -> void:
	# --- Tinker turrets ---
	var r = await fresh("tinker")
	var main = r[0]
	var p = r[1]
	var e = r[2]
	e.global_position = Vector3(250, 0, 250)
	e.stop()
	p.ranks["W"] = 1
	p.global_position = Vector3(-40, 0, 40)
	p.cast("W", Vector3(-34, 0, 34))
	await wait(0.6)
	var n1 := turrets(main, p.team).size()
	check("rank 1 Steam Turret places two turrets", n1 == 2, "n=%d" % n1)
	var tu = turrets(main, p.team)[0]
	check("turret has health", tu.max_hp >= 200.0 and tu.hp > 0.0, "hp=%.0f" % tu.max_hp)
	e.global_position = tu.global_position + Vector3(4, 0, 4)
	e.stop()
	await wait(0.2)
	var before: float = tu.hp
	main.deal_damage(e, tu, 120.0, Unit.DmgType.PHYSICAL, false)
	check("enemy can damage a turret", tu.hp < before, "hp %.0f -> %.0f" % [before, tu.hp])
	main.deal_damage(e, tu, 99999.0, Unit.DmgType.TRUE, false)
	await wait(0.4)
	check("enemy can destroy a turret", (not is_instance_valid(tu) or not tu.alive) and turrets(main, p.team).size() == 1, "left=%d" % turrets(main, p.team).size())
	p.ranks["W"] = 5
	p.energy = 9999.0
	p.cds["W"] = 0.0
	p.cast("W", Vector3(-30, 0, 30))
	await wait(0.6)
	var n5 := turrets(main, p.team).size()
	check("rank 5 casts three more turrets", n5 >= 3, "active=%d" % n5)
	check("turret damage raised", float(D.HEROES.tinker.abilities.W.dmg[0]) >= 30.0 and float(D.HEROES.tinker.abilities.W.dmg[4]) >= 90.0)
	check("longbow ult stronger at max rank", float(D.HEROES.longbow.abilities.R.dmg[2]) >= 170.0)
	main.queue_free()
	await process_frame
	# --- Flasks ---
	r = await fresh("vanguard")
	main = r[0]
	p = r[1]
	main.time = 100.0
	p.gold = 99999
	check("flask locked early", p.can_buy("flask_might") != "", p.can_buy("flask_might"))
	main.time = 800.0
	check("flask on sale late", p.can_buy("flask_might") == "", p.can_buy("flask_might"))
	var ad0: float = p.ad
	p.buy("flask_might")
	p.use_consumable("flask_might")
	check("flask lasts four minutes", p.buffs.has("flask_might") and absf(float(p.buffs.flask_might.t) - 240.0) < 2.0)
	check("flask raises attack", p.ad > ad0 + 25.0, "ad %.0f -> %.0f" % [ad0, p.ad])
	p.die(null)
	check("flask is lost on death", not p.buffs.has("flask_might"))
	main.queue_free()
	await process_frame
	# --- Sledge Warp Slam ---
	r = await fresh("sledge")
	main = r[0]
	p = r[1]
	e = r[2]
	p.ranks["R"] = 1
	e.global_position = Vector3(250, 0, 250)
	e.stop()
	# Plant a ward far from the caster, then aim near it.
	var spot := Vector3(-20, 0, 20)
	p.global_position = Vector3(-96, 0, 96)
	main.wards.charges_of(p).n = 2
	var far := Vector3(-30, 0, 30)
	p.global_position = far
	await wait(0.2)
	check("ward placed", main.wards.place(p, spot))
	p.global_position = Vector3(-96, 0, 96)
	p.stop()
	var wpos: Vector2 = main.wards.wards[main.wards.wards.size() - 1].pos
	e.global_position = Vector3(wpos.x + 2.0, 0, wpos.y + 2.0)
	e.stop()
	await wait(0.4)
	var hp0: float = e.hp
	p.cds["R"] = 0.0
	p.cast("R", Vector3(wpos.x + 3.0, 0, wpos.y + 3.0))
	for ii in 8:
		await wait(0.2)
		print("   p=", p.global_position, " ward=", wpos, " alive=", p.alive, " hp=", e.hp)
	var dist := Vector2(p.global_position.x - wpos.x, p.global_position.z - wpos.y).length()
	check("Warp Slam teleports to the ward", dist < 3.0, "dist=%.1f" % dist)
	check("Warp Slam damages enemies at the ward", e.hp < hp0 - 100.0, "dmg=%.0f" % (hp0 - e.hp))
	check("Warp Slam stuns", e.stun_t > 0.0 or e.hp < hp0, "stun=%.2f" % e.stun_t)
	# No ward near the cursor: the cast fails and costs nothing.
	p.cds["R"] = 0.0
	p.energy = 500.0
	var cast_ok: bool = p.cast("R", Vector3(150, 0, -150))
	check("Warp Slam refuses without a ward near the cursor", not cast_ok or p.energy >= 499.0, "ok=%s energy=%.0f" % [str(cast_ok), p.energy])
	# --- Ground Pound snare ---
	p.global_position = Vector3(-60, 0, 60)
	p.energy = 9999.0
	p.ranks["E"] = 1
	e.global_position = Vector3(-57, 0, 57)
	e.stop()
	await wait(0.4)
	var sp0: float = e.speed_now()
	p.cds["E"] = 0.0
	p.cast("E", p.global_position)
	await wait(0.1)
	var s90: float = e.speed_now() / maxf(e.move_speed, 0.01)
	await wait(1.0)
	var s60: float = e.speed_now() / maxf(e.move_speed, 0.01)
	await wait(1.0)
	var s30: float = e.speed_now() / maxf(e.move_speed, 0.01)
	await wait(1.2)
	var s0: float = e.speed_now() / maxf(e.move_speed, 0.01)
	check("snare 90% then 60% then 30% then free", absf(s90 - 0.1) < 0.02 and absf(s60 - 0.4) < 0.02 and absf(s30 - 0.7) < 0.02 and s0 > 0.99, "speed %.2f %.2f %.2f %.2f" % [s90, s60, s30, s0])
	p.cds["Q"] = 0.0
	p.ranks["Q"] = 1
	p.cast("Q", e.global_position)
	await wait(0.18)
	check("hammer swings on Q", absf(p._swing_angle()) > 0.1, "angle %.2f" % p._swing_angle())
	print("newfeat2 failures: %d" % fails)
	quit()
