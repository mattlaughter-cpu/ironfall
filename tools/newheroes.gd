extends SceneTree
## Heal, and Lodestone's pull-and-root.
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
	main.start_match("lodestone")
	await wait(0.4)
	var p = main.player
	for s in ["Q", "W", "E", "R"]:
		p.ranks[s] = 1
	p.energy = 9999.0
	var foes := []
	for h in main.heroes:
		if h.team != p.team and foes.size() < 2:
			foes.append(h)
	for h in main.heroes:
		if h != p and h not in foes:
			park(h, Vector3(220, 0, 220))
	for u in main.units:
		if u.kind == Unit.Kind.MINION:
			u.alive = false
	var origin := Vector3(-36, 0, 36)
	park(p, origin)
	park(foes[0], origin + Vector3(8, 0, 0))
	park(foes[1], origin + Vector3(0, 0, 7))
	await wait(0.5)
	var d0: float = foes[0].global_position.distance_to(p.global_position)
	p.cast("R", p.global_position)
	await wait(0.7)
	var d1: float = foes[0].global_position.distance_to(p.global_position)
	check("lodestone: pulls enemies in", d1 < d0 - 3.0, "%.1f -> %.1f" % [d0, d1])
	check("lodestone: roots them", foes[0].root_t > 1.0 and foes[1].root_t > 1.0, "root %.2f / %.2f" % [foes[0].root_t, foes[1].root_t])
	var pos_held: Vector3 = foes[0].global_position
	foes[0].order_move(origin + Vector3(20, 0, 0))
	await wait(0.3)
	check("rooted unit cannot walk off", foes[0].global_position.distance_to(pos_held) < 0.4)
	# Healing.
	p.hp = p.max_hp * 0.4
	var before: float = p.hp
	main.heal(p, p, 200.0)
	check("heal restores health", p.hp > before + 150.0, "gained %.0f" % (p.hp - before))
	print("NEW HEROES: %d passed, %d failed" % [passes, fails])
	quit()
