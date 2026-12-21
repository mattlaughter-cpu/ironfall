extends SceneTree
func _init() -> void:
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	main.start_match("vanguard")
	await create_timer(0.4).timeout
	main.toggle_pause()
	var ok1: bool = main.paused and main.get_tree().paused and main.process_mode == Node.PROCESS_MODE_ALWAYS and main.hud.menu.visible
	print("PASS pause engages" if ok1 else "FAIL pause engages")
	main.toggle_pause()
	var ok2: bool = not main.paused and not main.get_tree().paused and main.process_mode == Node.PROCESS_MODE_INHERIT and not main.hud.menu.visible
	print("PASS pause releases" if ok2 else "FAIL pause releases")
	quit()
