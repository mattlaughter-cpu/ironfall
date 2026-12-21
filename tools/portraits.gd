extends Node3D
## Renders a 512² bust of every hero into assets/ui/portraits/<id>.png.
## godot --path . --windowed --resolution 512x512 res://tools/portraits.tscn

const D = preload("res://scripts/data.gd")
const Env = preload("res://scripts/world_env.gd")
const HeroScript = preload("res://scripts/hero.gd")

var time := 0.0
var fx = null
var started := false


func get_world_nav() -> RID:
	return get_world_3d().navigation_map


func _ready() -> void:
	var out_dir := "res://assets/ui/portraits"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_dir))
	var vp := SubViewport.new()
	vp.size = Vector2i(512, 512)
	vp.own_world_3d = true
	vp.transparent_bg = false
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var world := Node3D.new()
	vp.add_child(world)
	_studio(world)
	var cam := Camera3D.new()
	cam.fov = 28.0
	cam.current = true
	world.add_child(cam)
	for id in D.HERO_ORDER:
		var h = HeroScript.new()
		h.setup_hero(id, 0, self)
		world.add_child(h)
		h.global_position = Vector3.ZERO
		h.facing = 0.45
		if h.model:
			h.model.rotation.y = h.facing
		if h.has_method("update_parts"):
			h.update_parts(0.016)
		await get_tree().process_frame
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		_frame_cam(cam, h)
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var img: Image = vp.get_texture().get_image()
		if img.get_format() != Image.FORMAT_RGBA8:
			img.convert(Image.FORMAT_RGBA8)
		var path := "%s/%s.png" % [out_dir, id]
		img.save_png(path)
		print("portrait ", id, " -> ", path)
		h.queue_free()
		await get_tree().process_frame
	print("PORTRAITS_DONE ", D.HERO_ORDER.size())
	get_tree().quit()


func _studio(world: Node) -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.07, 0.045, 0.03)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.42, 0.32)
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.15
	env.glow_enabled = true
	env.glow_intensity = 0.45
	we.environment = env
	world.add_child(we)
	var key := DirectionalLight3D.new()
	key.light_color = Color(1.0, 0.82, 0.58)
	key.light_energy = 2.1
	key.rotation_degrees = Vector3(-28, 40, 0)
	world.add_child(key)
	var fill := DirectionalLight3D.new()
	fill.light_color = Color(0.55, 0.62, 0.85)
	fill.light_energy = 0.7
	fill.rotation_degrees = Vector3(-15, -130, 0)
	world.add_child(fill)
	var rim := DirectionalLight3D.new()
	rim.light_color = Color(1.0, 0.7, 0.35)
	rim.light_energy = 1.1
	rim.rotation_degrees = Vector3(-10, 170, 0)
	world.add_child(rim)


func _frame_cam(cam: Camera3D, h: Node3D) -> void:
	var aabb := _mesh_aabb(h)
	if aabb.size == Vector3.ZERO:
		aabb = AABB(Vector3(-1, 0, -1), Vector3(2, 4.2, 2))
	var c := aabb.get_center()
	# Bust: bias toward the head, 3/4 from the right-front.
	c.y = aabb.position.y + aabb.size.y * 0.62
	var span := maxf(aabb.size.y, maxf(aabb.size.x, aabb.size.z))
	var dist := clampf(span * 1.55, 4.2, 11.0)
	cam.position = c + Vector3(dist * 0.42, span * 0.12, dist * 0.88)
	cam.look_at(c)


func _mesh_aabb(n: Node) -> AABB:
	var a := AABB()
	var first := true
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null:
			continue
		var b: AABB = mi.global_transform * mi.get_aabb()
		if first:
			a = b
			first = false
		else:
			a = a.merge(b)
	return a


func _process(delta: float) -> void:
	time += delta
