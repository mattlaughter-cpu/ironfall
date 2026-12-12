extends SceneTree
## Cleave, dual-wield and whirlwind checks for Ronin.
const Unit = preload("res://scripts/unit.gd")
var main
var passes := 0
var fails := 0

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

func _init() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	main.start_match("ronin")
	await wait(0.4)
	var p = main.player
	for s in ["Q", "W", "E", "R"]:
		p.ranks[s] = 1
	p.energy = 9999.0
	var foes := []
	for h in main.heroes:
		if h.team != p.team and foes.size() < 3:
			foes.append(h)
	for h in main.heroes:
		if h != p and h not in foes:
			park(h, Vector3(200, 0, 200))
	for u in main.units:
		if u.kind == Unit.Kind.MINION:
			u.alive = false
	var origin := Vector3(-40, 0, 40)
	park(p, origin)
	p.facing = 0.0
	# In front, off to the side, and behind.
	park(foes[0], origin + Vector3(0, 0, 3.5))
	park(foes[1], origin + Vector3(1.4, 0, 3.2))
	park(foes[2], origin + Vector3(0, 0, -3.5))
	await wait(0.1)
	var hp := []
	for f in foes:
		hp.append(f.hp)
	p._release_attack(foes[0])
	await wait(0.05)
	check("cleave: hits the enemy in front", foes[1].hp < hp[1] - 20.0, "lost %.0f" % (hp[1] - foes[1].hp))
	check("cleave: primary target not double-hit", foes[0].hp > hp[0] - p.ad * 1.1, "lost %.0f" % (hp[0] - foes[0].hp))
	check("cleave: spares the enemy behind", foes[2].hp == hp[2], "lost %.0f" % (hp[2] - foes[2].hp))
	check("off-hand sword hidden before level 6", not p._offhand_out and p._offhand != null)
	# Level up to 6.
	while p.level < 6:
		p.gain_xp(p.xp_to_next())
	await wait(0.3)
	check("second sword drawn at level 6", p._offhand_out and (p._offhand.node as Node3D).visible)
	for f in foes:
		f.hp = f.max_hp
	var side_before: float = foes[1].hp
	p._release_attack(foes[0])
	await wait(0.25)
	var info := "lost %.0f, ad %.0f" % [side_before - foes[1].hp, p.ad]
	check("dual wield: follow-up hit lands", foes[1].hp < side_before - p.ad * 0.8, info)
	# Whirlwind: everyone around him, several times.
	var i := 0
	for f in foes:
		park(f, origin + Vector3(0, 0, 2.0 + i * 2.5))
		f.hp = f.max_hp
		i += 1
	await wait(0.05)
	var before := {}
	for f in foes:
		before[f] = f.hp
	p.cast("E", origin + Vector3(0, 0, 9))
	await wait(1.0)
	var hits := 0
	for f in foes:
		var each: float = p.ad * 0.45 + 40.0
		if before[f] - f.hp > each * 2.2:
			hits += 1
	check("whirlwind: hits everyone around him more than once", hits == 3, "%d/3 multi-hit" % hits)
	print("RONIN TEST: %d passed, %d failed" % [passes, fails])
	quit()
