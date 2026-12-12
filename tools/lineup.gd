extends Node3D
## Debug lineup: the four mech platforms side by side for both teams, on a plain plinth.
## tools/shot.sh res://tools/lineup.tscn out.png [--team=1]

const D = preload("res://scripts/data.gd")
const Env = preload("res://scripts/world_env.gd")
const HeroScript = preload("res://scripts/hero.gd")

var _heroes: Array = []
var time := 0.0
var fx = null


func get_world_nav() -> RID:
	return get_world_3d().navigation_map


func _ready() -> void:
	Env.build(self)
	var floor := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(80, 40)
	floor.mesh = pm
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.22, 0.2, 0.18)
	fm.roughness = 0.9
	floor.material_override = fm
	add_child(floor)
	var team := 0
	var out := "/tmp/lineup.png"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--team="):
			team = int(a.trim_prefix("--team="))
		elif a.begins_with("--out="):
			out = a.trim_prefix("--out=")
	var i := 0
	for id in D.HERO_ORDER:
		var h = HeroScript.new()
		h.setup_hero(id, team, self)
		add_child(h)
		if int(D.HEROES[id].get("dual_level", 0)) > 0:
			h.unlock_offhand()
		h.global_position = Vector3((i - (D.HERO_ORDER.size() - 1) * 0.5) * 7.0, 0, 0)
		h.facing = 0.35
		h.model.rotation.y = h.facing
		var l := Label3D.new()
		l.text = "%s\n%s" % [D.HEROES[id].name, D.FRAMES[D.HEROES[id].frame].name]
		l.font_size = 64
		l.pixel_size = 0.012
		l.position = Vector3((i - (D.HERO_ORDER.size() - 1) * 0.5) * 7.0, 0.3, 3.2)
		l.rotation.x = -PI * 0.35
		add_child(l)
		_heroes.append(h)
		if "--kit" in OS.get_cmdline_user_args():
			var fams: Array = D.FRAMES[D.HEROES[id].frame].families
			for f in fams:
				var best := ""
				for item_id in D.ITEM_ORDER:
					if D.ITEMS[item_id].family == f:
						best = item_id
				h.mount_hardware(best)
		i += 1
	var cam := Camera3D.new()
	cam.fov = 38
	add_child(cam)
	cam.position = Vector3(float(OS.get_environment("LINEUP_X")) if OS.get_environment("LINEUP_X") != "" else 0.0, float(OS.get_environment("LINEUP_Y")) if OS.get_environment("LINEUP_Y") != "" else 11.0, float(OS.get_environment("LINEUP_D")) if OS.get_environment("LINEUP_D") != "" else 33.0)
	cam.look_at(Vector3(cam.position.x, 2.6, 0))
	await get_tree().create_timer(3.0).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out)
	print("saved ", out)
	get_tree().quit()


func _process(delta: float) -> void:
	time += delta
	for h in _heroes:
		if h.has_method("update_parts"):
			h.update_parts(delta)
