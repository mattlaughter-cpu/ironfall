extends Node3D
## Debug harness: build the map, place the camera, save a screenshot, quit.
## godot --path . res://tools/shot.tscn -- --cam=x,z[,height,back] --out=/path.png

const MapScript = preload("res://scripts/map.gd")
const Env = preload("res://scripts/world_env.gd")

func _ready() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Env.build(self)
	var map := MapScript.new()
	add_child(map)
	var t0 := Time.get_ticks_msec()
	map.build()
	print("map built in ", Time.get_ticks_msec() - t0, " ms")
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=")
		if kv.size() == 2:
			args[kv[0]] = kv[1]
	var cam := Camera3D.new()
	cam.fov = 40
	add_child(cam)
	var c: PackedStringArray = args.get("cam", "-92,40").split(",")
	var look := Vector3(float(c[0]), 0, float(c[1]))
	var h := float(c[2]) if c.size() > 2 else 34.0
	var back := float(c[3]) if c.size() > 3 else 24.0
	cam.position = look + Vector3(0, h, back)
	cam.look_at(look)
	cam.far = 600
	await get_tree().create_timer(float(args.get("wait", "4"))).timeout
	var img := get_viewport().get_texture().get_image()
	img.save_png(args.get("out", "/tmp/shot.png"))
	print("saved ", args.get("out", "/tmp/shot.png"))
	get_tree().quit()
