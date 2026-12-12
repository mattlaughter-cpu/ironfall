extends SceneTree
## Headless functional test for Deadeye's and Hound's abilities.
## godot --headless --path . -s res://tools/abilitytest.gd
## Prints PASS/FAIL per check and a summary line.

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


func enemy_hero(id: String):
	for h in main.heroes:
		if h.team != main.player.team and h.hero_id == id:
			return h
	return null


## Freeze a unit for the test: no bot brain, no orders.
func park(h, pos: Vector3) -> void:
	h.bot = null
	h.stop()
	h.global_position = pos
	h.hp = h.max_hp
	h.dash = null


func _init() -> void:
	var packed: PackedScene = load("res://scenes/main.tscn")
	main = packed.instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	main.start_match("deadeye")
	await wait(0.5)
	var p = main.player
	for s in ["Q", "W", "E", "R"]:
		p.ranks[s] = 1
	p.energy = 9999.0
	p.max_energy = 9999.0
	# Make sure a Hound exists on the enemy team (bot rosters are random): spawn one if needed.
	var hound = enemy_hero("hound")
	if hound == null:
		hound = main._spawn_hero("hound", 1 - p.team, "jungle", false)
		await wait(0.2)
	print("enemy test unit: ", hound.hero_id)
	# Remove everyone else from the area.
	for h in main.heroes:
		if h != p and h != hound:
			park(h, Vector3(-200, 0, -200) if h.team == p.team else Vector3(200, 0, 200))
	for u in main.units:
		if u.kind == Unit.Kind.MINION:
			u.alive = false
			u.visible = false
	var origin := Vector3(-30, 0, 30)
	var fwd := (Vector3(-14, 0, 14) - origin).normalized()

	# --- Longshot -------------------------------------------------------------------------------
	park(p, origin)
	park(hound, origin + fwd * 30.0)
	await wait(0.2)
	var hp0: float = hound.hp
	var ok: bool = p.cast("Q", hound.global_position)
	await wait(0.2)
	check("snipe: channel roots caster", p.channel_t > 0.0, "channel_t=%.2f" % p.channel_t)
	await wait(1.0)
	check("snipe: hits at range", hound.hp < hp0 - 50.0, "cast=%s dmg=%.0f" % [ok, hp0 - hound.hp])

	# --- Oil Slick ------------------------------------------------------------------------------
	park(hound, origin + fwd * 12.0)
	hound.hp = hound.max_hp
	p.cds["W"] = 0.0
	p.cast("W", hound.global_position)
	var stunned := false
	for i in 20:
		await wait(0.05)
		stunned = stunned or hound.stun_t > 0.0
	check("oil: enemy slips (stun)", stunned)
	var rot_x: float = hound.model.rotation.x if hound.model else 0.0
	print("      model tilt during slip: %.2f" % rot_x)
	await wait(1.5)
	check("oil: only slips once per slick", hound.stun_t <= 0.0, "stun_t=%.2f" % hound.stun_t)

	# --- Phase Anchor ---------------------------------------------------------------------------
	park(hound, Vector3(200, 0, 200))
	park(p, origin)
	await wait(0.1)
	var start: Vector3 = p.global_position
	p.cast("E", start + fwd * 10.0)
	await wait(0.1)
	var moved: float = p.global_position.distance_to(start)
	check("anchor: teleports out", moved > 6.0, "moved=%.1f" % moved)
	check("anchor: recast pending", p.recast.has("E") and p.can_cast("E"))
	await wait(0.5)
	p.cast("E", Vector3.ZERO)
	await wait(0.1)
	check("anchor: second press returns", p.global_position.distance_to(start) < 1.0, "dist=%.2f" % p.global_position.distance_to(start))
	check("anchor: full cooldown after return", p.cds["E"] > 5.0, "cd=%.1f" % p.cds["E"])
	p.cds["E"] = 0.0
	p.cast("E", start + fwd * 10.0)
	await wait(3.3)
	check("anchor: window expires -> stays, on cooldown", not p.recast.has("E") and p.cds["E"] > 3.0 and p.global_position.distance_to(start) > 6.0, "cd=%.1f" % p.cds["E"])

	# --- Voltaic Barrier ------------------------------------------------------------------------
	park(p, origin)
	park(hound, origin + fwd * 3.0)
	p.hp = p.max_hp
	p.cast("R", p.global_position)
	await wait(0.1)
	var php: float = p.hp
	var hhp: float = hound.hp
	main.deal_damage(hound, p, 200.0, Unit.DmgType.TRUE, false)
	var taken: float = php - p.hp
	check("voltaic: damage reduced", taken > 50.0 and taken < 150.0, "took %.0f of 200" % taken)
	check("voltaic: attacker electrocuted", hound.hp < hhp, "attacker lost %.0f" % (hhp - hound.hp))

	# ================================ HOUND (as the player) ===================================
	print("--- switching roles: Hound abilities vs Deadeye ---")
	var dead = p
	var hd = hound
	for s in ["Q", "W", "E", "R"]:
		hd.ranks[s] = 1
		hd.cds[s] = 0.0
	hd.energy = 9999.0
	hd.max_energy = 9999.0

	# Hook
	park(dead, origin + fwd * 16.0)
	park(hd, origin)
	dead.buffs.erase("voltaic")
	await wait(0.1)
	var d0: float = hd.global_position.distance_to(dead.global_position)
	print("      hook can_cast=", hd.can_cast("Q"), " stun=", hd.stun_t, " silence=", hd.silence_t, " cd=", hd.cds["Q"], " dash=", hd.dash)
	print("      dead targetable=", dead.targetable(), " alive=", dead.alive, " team=", dead.team, " hd.team=", hd.team, " dead.pos=", dead.global_position, " hd.pos=", hd.global_position)
	var cast_ok: bool = hd.cast("Q", dead.global_position)
	print("      hook cast=", cast_ok, " projectiles=", main.projectiles.size())
	for i in 6:
		await wait(0.15)
		var pr = null
		for q in main.projectiles:
			if is_instance_valid(q) and q.src == hd:
				pr = q
		print("      t+%.2f dist=%.1f dead.dash=%s dead.hp=%.0f proj=%s range_left=%s" % [0.15 * (i + 1), hd.global_position.distance_to(dead.global_position), str(dead.dash != null), dead.hp, str(pr.global_position.round()) if pr else "-", str(pr.range_left) if pr else "-"])
	var d1: float = hd.global_position.distance_to(dead.global_position)
	check("hook: pulls enemy in", d1 < d0 - 8.0, "%.1f -> %.1f" % [d0, d1])

	# Jammer cancels Deadeye's anchor return + silences
	park(dead, origin + fwd * 8.0)
	dead.cds["E"] = 0.0
	dead.cast("E", dead.global_position + fwd * 6.0)
	await wait(0.05)
	var had_recast: bool = dead.recast.has("E")
	hd.cds["W"] = 0.0
	hd.cast("W", dead.global_position)
	await wait(0.05)
	check("jammer: silences", dead.silence_t > 0.0 and not dead.can_cast("Q"), "silence=%.2f" % dead.silence_t)
	check("jammer: cancels pending anchor return", had_recast and not dead.recast.has("E"))

	# Mag-Clamps vs oil
	park(dead, origin + fwd * 10.0)
	dead.silence_t = 0.0
	hd.cds["E"] = 0.0
	hd.cast("E", hd.global_position)
	dead.cds["W"] = 0.0
	dead.ranks["W"] = 1
	dead.energy = 9999.0
	dead.cast("W", hd.global_position)
	var hd_stunned := false
	for i in 20:
		await wait(0.05)
		hd_stunned = hd_stunned or hd.stun_t > 0.0
	check("clamps: immune to oil slip", not hd_stunned and hd.buffs.has("clamps"))
	hd.apply_slow(0.5, 2.0)
	check("clamps: immune to slows", hd.slows.is_empty())

	# Breach strips the barrier
	park(dead, origin + fwd * 6.0)
	park(hd, origin)
	dead.hp = dead.max_hp
	dead.cds["R"] = 0.0
	dead.energy = 9999.0
	dead.cast("R", dead.global_position)
	dead.add_shield(100.0, 5.0)
	await wait(0.1)
	var dhp: float = dead.hp
	hd.cds["R"] = 0.0
	hd.cast("R", dead.global_position, dead)
	await wait(0.6)
	check("breach: barrier + shield stripped", not dead.buffs.has("voltaic") and dead.shield <= 0.0)
	check("breach: damage dealt", dead.hp < dhp - 100.0, "dmg=%.0f" % (dhp - dead.hp))
	check("breach: Hound insulated", hd.buffs.has("insulated"))
	# Insulated Hound isn't shocked by a fresh barrier.
	dead.cds["R"] = 0.0
	dead.stun_t = 0.0
	dead.cast("R", dead.global_position)
	var hd_hp: float = hd.hp
	main.deal_damage(hd, dead, 100.0, Unit.DmgType.TRUE, false)
	check("insulated: no shock back", hd.hp >= hd_hp - 0.01, "lost %.1f" % (hd_hp - hd.hp))

	print("ABILITY TEST: %d passed, %d failed" % [passes, fails])
	quit()
