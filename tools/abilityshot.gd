extends SceneTree
## Visual test for Deadeye/Hound abilities: sets up a staged scene and saves a screenshot.
## args: --scene=<snipe|oil|anchor|barrier|hook> --out=<png>
const Unit = preload("res://scripts/unit.gd")
var main

func wait(t: float) -> void:
	await create_timer(t).timeout

func enemy_hero():
	for h in main.heroes:
		if h.team != main.player.team and h.hero_id == "hound":
			return h
	for h in main.heroes:
		if h.team != main.player.team:
			return h
	return null

func park(h, pos: Vector3) -> void:
	h.bot = null
	h.stop()
	h.global_position = pos
	h.hp = h.max_hp
	h.dash = null

func _init() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--") and "=" in a:
			var p := a.substr(2).split("=")
			args[p[0]] = p[1]
	var scene: String = args.get("scene", "snipe")
	var out: String = args.get("out", "/tmp/ab.png")
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	main.start_match("deadeye" if scene != "hook" else "hound")
	await wait(0.6)
	var p = main.player
	for s in ["Q", "W", "E", "R"]:
		p.ranks[s] = 1
	p.energy = 9999.0
	p.max_energy = 9999.0
	var e = enemy_hero()
	for h in main.heroes:
		if h != p and h != e:
			park(h, Vector3(-200, 0, -200) if h.team == p.team else Vector3(200, 0, 200))
	for u in main.units:
		if u.kind == Unit.Kind.MINION:
			u.alive = false
			u.visible = false
	var origin := Vector3(-14, 0, 14)
	var fwd := Vector3(-1, 0, 1).normalized()
	main.cam.locked = false
	main.cam.edge_pan = false
	main.cam.zoom = 0.75
	match scene:
		"snipe":
			park(p, origin)
			park(e, origin + fwd * 26.0)
			p.facing = atan2(fwd.x, fwd.z)
			p.model.rotation.y = p.facing
			p.cast("Q", e.global_position)
			await wait(0.35)
			main.cam.look_at_point(origin + fwd * 10.0)
		"oil":
			park(p, origin + fwd * -6.0)
			park(e, origin)
			p.cast("W", e.global_position)
			await wait(1.0)
			main.cam.look_at_point(e.global_position)
		"anchor":
			park(p, origin)
			park(e, Vector3(200, 0, 200))
			p.cast("E", origin + fwd * 9.0)
			await wait(0.3)
			main.cam.look_at_point(origin + fwd * 4.0)
		"barrier":
			park(p, origin)
			park(e, origin + fwd * 4.0)
			p.cast("R", p.global_position)
			await wait(0.5)
			main.deal_damage(e, p, 120.0, Unit.DmgType.TRUE, false)
			await wait(0.1)
			main.cam.look_at_point(origin)
		"hook":
			park(p, origin)
			park(e, origin + fwd * 14.0)
			p.cast("Q", e.global_position)
			await wait(0.32)
			main.cam.look_at_point(origin + fwd * 7.0)
	await wait(0.15)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out)
	print("saved ", out)
	quit()
