extends SceneTree
## Checks that every hero's primary damage ability (Q) damages a vulnerable enemy structure.
## Run: godot --headless --path . -s res://tools/qstruct.gd [-- --heroes=a,b]
const D = preload("res://scripts/data.gd")
const Unit = preload("res://scripts/unit.gd")


func wait(t: float) -> void:
	await create_timer(t).timeout


func _init() -> void:
	var only: PackedStringArray = []
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--heroes="):
			only = a.substr(9).split(",")
	var fails := 0
	for hid in D.HEROES.keys():
		if only.size() > 0 and not (hid in only):
			continue
		var q: Dictionary = D.HEROES[hid].abilities.Q
		if not q.has("dmg") and not q.has("ad_ratio") and not q.has("ap_ratio"):
			print("SKIP  %-10s Q=%s (no damage)" % [hid, q.name])
			continue
		var main = load("res://scenes/main.tscn").instantiate()
		root.add_child(main)
		await process_frame
		await process_frame
		main.start_match(hid)
		await wait(0.5)
		var p = main.player
		p.ranks["Q"] = 1
		p.energy = 9999.0
		p.max_energy = 9999.0
		for h in main.heroes:
			if h != p:
				h.bot = null
				h.stop()
				h.global_position = Vector3(-300, 0, -300) if h.team == p.team else Vector3(300, 0, 300)
		for u in main.units:
			if u.kind == Unit.Kind.MINION:
				u.alive = false
				u.visible = false
		var st = null
		for s in main.structures:
			if s.team != p.team and s.alive and s.targetable() and s.skind == "outer":
				st = s
				break
		if st == null:
			print("SKIP  %-10s no vulnerable structure" % hid)
			main.queue_free()
			await process_frame
			continue
		var rng: float = float(q.get("range", 6.0))
		var d: float = st.radius + minf(rng * 0.45, 8.0)
		var dir := Vector3(-1, 0, 1).normalized()
		p.global_position = st.global_position + dir * d
		p.hp = 99999.0
		p.max_hp = 99999.0
		p.dash = null
		p.facing = atan2(-dir.x, -dir.z)
		var before: float = st.hp
		p.cast("Q", st.global_position)
		await wait(2.2)
		var dmg: float = before - st.hp
		var ok := dmg > 0.0
		if not ok:
			fails += 1
		print("%s  %-10s Q=%-16s kind=%-12s dmg=%.0f" % ["PASS" if ok else "FAIL", hid, q.name, q.kind, dmg])
		main.queue_free()
		await process_frame
		await process_frame
	print("qstruct failures: %d" % fails)
	quit()
