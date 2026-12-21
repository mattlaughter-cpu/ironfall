extends SceneTree
## Renders one frame of every hero's abilities for a visual pass.
## godot --headless --path . -s res://tools/vfxpass.gd -- --out=<dir> [--heroes=a,b] [--slot=Q]
const Unit = preload("res://scripts/unit.gd")
const Ab = preload("res://scripts/abilities.gd")

func wait(t: float) -> void:
	var t0 := Time.get_ticks_msec()
	while float(Time.get_ticks_msec() - t0) / 1000.0 < t:
		await process_frame

func _init() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--") and "=" in a:
			var p := a.substr(2).split("=")
			args[p[0]] = p[1]
	var out: String = args.get("out", "/tmp/vfx")
	var only: PackedStringArray = str(args.get("heroes", "")).split(",", false)
	var onlyslot: String = args.get("slot", "")
	DirAccess.make_dir_recursive_absolute(out)
	for hid in (only if only.size() > 0 else PackedStringArray(["vanguard", "razor", "longbow", "tesla", "ironclad", "zephyr", "deadeye", "hound", "ronin", "salve", "lodestone", "bellows", "icebox", "dozer", "rattler", "tinker", "sledge", "chrono"])):
		var main = load("res://scenes/main.tscn").instantiate()
		root.add_child(main)
		await process_frame
		await process_frame
		main.start_match(hid)
		print("started ", hid)
		await wait(0.6)
		print("waited")
		var p = main.player
		var e = null
		for h in main.heroes:
			if h.team != p.team and e == null:
				e = h
		for h in main.heroes:
			h.bot = null
			if h != p and h != e:
				h.stop()
				h.global_position = Vector3(-300, 0, -300) if h.team == p.team else Vector3(300, 0, 300)
		for u in main.units:
			if u.kind == Unit.Kind.MINION:
				u.alive = false
				u.visible = false
		e.bot = null
		e.max_hp = 99999.0
		e.hp = 99999.0
		for s in ["Q", "W", "E", "R"]:
			p.ranks[s] = 1
		p.energy = 9999.0
		p.max_energy = 9999.0
		var origin := Vector3(-30, 0, 30)
		var fwd := Vector3(-1, 0, 1).normalized()
		main.cam.locked = false
		main.cam.edge_pan = false
		main.cam.zoom = 0.55
		main.cam.pitch_deg = 42.0
		print("loop start, p=", p, " e=", e)
		for s in ["Q", "W", "E", "R"]:
			if onlyslot != "" and s != onlyslot:
				continue
			print("slot ", s)
			var kind: String = Ab.aim_type(p, s)
			print("  placing")
			p.global_position = origin
			p.stop()
			p.facing = atan2(fwd.x, fwd.z)
			e.global_position = origin + fwd * 9.0
			e.stop()
			p.cds[s] = 0.0
			p.energy = 9999.0
			print("  placed")
			var aim: Vector3 = origin + fwd * 14.0
			var unit = null
			if kind == "unit":
				unit = e
				aim = e.global_position
			elif kind == "self":
				aim = origin
			elif kind == "ally":
				unit = p
			var t_shot := 0.35
			if kind == "point":
				t_shot = 0.9
			print("  casting ", kind)
			p.cast(s, aim, unit)
			print("  cast done, waiting ", t_shot)
			await wait(t_shot)
			print("  waited, grabbing")
			await RenderingServer.frame_post_draw
			var img: Image = main.get_viewport().get_texture().get_image()
			print("  got image ", img.get_width() if img else 0)
			img.save_png("%s/%s_%s.png" % [out, hid, s])
			print("shot ", hid, " ", s)
			await wait(0.3)
		main.queue_free()
		await process_frame
		print("done ", hid)
	quit()
