extends PanelContainer
## Purchase popup: a small brass-framed window with a live 3D close-up of the player's mech while
## the new hardware morphs onto it, plus the item name. ~2.8 s, then it fades away.

const D = preload("res://scripts/data.gd")
const Kits = preload("res://scripts/kits.gd")
const Hardware = preload("res://scripts/hardware.gd")
const Steam = preload("res://scripts/steam.gd")

var hud
var vp: SubViewport
var world: Node3D
var cam: Camera3D
var title: Label
var sub: Label
var stats: Label
var _t := -1.0
var _orbit := 0.0
var _focus := Vector3.ZERO
var _cam_dir := Vector3(0.6, 0.3, 1.0)
var _cam_dist := 4.5
var _mech: Node3D
var _mech_model := ""


func setup(h) -> void:
	hud = h
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(380, 0)
	add_theme_stylebox_override("panel", h._style(Color(0.09, 0.065, 0.045, 0.95), Color(0.85, 0.64, 0.32, 0.9), 8, 2))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(v)
	sub = h._label(v, "HARDWARE MOUNTED", 13, Color(0.8, 0.66, 0.45))
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var svc := SubViewportContainer.new()
	svc.custom_minimum_size = Vector2(360, 240)
	svc.stretch = true
	svc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(svc)
	vp = SubViewport.new()
	vp.own_world_3d = true
	vp.transparent_bg = false
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	svc.add_child(vp)
	world = Node3D.new()
	vp.add_child(world)
	_build_stage()
	title = h._label(v, "", 24, Color(0.98, 0.8, 0.45))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stats = h._label(v, "", 14, Color(0.9, 0.86, 0.78))
	stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	visible = false


func _build_stage() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.07, 0.05, 0.035)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.45, 0.35)
	env.ambient_light_energy = 0.5
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.glow_enabled = true
	env.glow_intensity = 0.8
	we.environment = env
	world.add_child(we)
	var key := DirectionalLight3D.new()
	key.light_color = Color(1.0, 0.82, 0.6)
	key.light_energy = 1.6
	key.rotation_degrees = Vector3(-35, 35, 0)
	world.add_child(key)
	var rim := DirectionalLight3D.new()
	rim.light_color = Color(0.6, 0.7, 1.0)
	rim.light_energy = 0.8
	rim.rotation_degrees = Vector3(-20, 200, 0)
	world.add_child(rim)
	# Workshop floor disc.
	var floor := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 4.0
	cm.bottom_radius = 4.0
	cm.height = 0.2
	cm.radial_segments = 40
	floor.mesh = cm
	floor.material_override = Steam.iron(1.0)
	floor.position.y = -0.1
	world.add_child(floor)
	Steam.band(world, 4.0, Vector3(0, 0.02, 0), Steam.brass(), 0.15)
	cam = Camera3D.new()
	cam.fov = 40
	world.add_child(cam)


func show_item(hero, item_id: String) -> void:
	var it: Dictionary = D.ITEMS[item_id]
	title.text = it.name
	var parts := []
	for k in it.stats:
		var v = it.stats[k]
		var label: String = {"hp": "HP", "ad": "ATK", "ap": "POWER", "armor": "ARMOR", "as": "ATK SPD", "speed": "MOVE", "cdr": "COOLDOWN", "regen": "REGEN", "energy": "ENERGY", "lifesteal": "LIFESTEAL", "hit_slow": "SLOW ON HIT", "phys_vamp": "PHYS VAMP", "spell_vamp": "SPELL VAMP", "thorns": "REFLECT"}.get(k, k.to_upper())
		if k in ["as", "cdr", "lifesteal", "hit_slow", "phys_vamp", "spell_vamp", "thorns"]:
			parts.append("+%d%% %s" % [int(round(v * 100)), label])
		else:
			parts.append("+%s %s" % [str(v), label])
	stats.text = "  ·  ".join(parts) if parts.size() > 0 else it.desc
	sub.text = "HARDWARE MOUNTED · TIER %d %s" % [int(it.tier), String(it.family).to_upper()] if it.family != "consumable" else "SUPPLIES STOWED"
	_rebuild_mech(hero)
	# Device on the mech copy.
	for c in world.get_children():
		if c.name.begins_with("HW_"):
			c.queue_free()
	var sk: Skeleton3D = _mech.find_children("*", "Skeleton3D", true, false)[0] if _mech else null
	var sc: float = hero._model_scale / 0.6
	if sk and Kits.handles(hero, it.family):
		# Platforms with their own kit: show the upgraded piece(s) of that slot on the copy.
		var first := true
		for e in Kits.pieces(String(hero.hero_id), hero.team, it.family, int(it.tier)):
			var bi2 := sk.find_bone(e.bone)
			var bp: Vector3 = (sk.global_transform * sk.get_bone_global_rest(bi2)).origin if bi2 >= 0 else Vector3(0, hero.height * 0.7, 0)
			var node: Node3D = e.node
			node.name = "HW_kit"
			world.add_child(node)
			node.global_transform = Transform3D(e.basis, bp + e.offset * sc)
			node.scale = Vector3.ONE * sc * float(e.kscale)
			Hardware.assemble(node, 1.8, 0.5)
			if first:
				first = false
				_focus = node.global_position
				var horiz := Vector3(e.offset.x, 0, e.offset.z)
				_cam_dir = ((horiz.normalized() if horiz.length() > 0.2 else Vector3(0, 0, 1)) + Vector3(0.45, 0.35, 0.6)).normalized()
				_cam_dist = 3.4 * sc
				_sparks(node.global_position)
	elif sk and it.family != "consumable":
		var m := Hardware.mount_for(it.family, sk)
		var bi := sk.find_bone(m[0])
		if bi < 0 and hero.BONE_ALIAS.has(m[0]):
			bi = sk.find_bone(hero.BONE_ALIAS[m[0]])
		var bone_pos: Vector3 = (sk.global_transform * sk.get_bone_global_rest(bi)).origin if bi >= 0 else Vector3(0, hero.height * 0.7, 0)
		var dev := Hardware.build(it.family, int(it.tier), hero.team, item_id)
		world.add_child(dev)
		dev.global_transform = Transform3D(m[2], bone_pos + m[1] * sc)
		dev.scale = Vector3.ONE * sc
		_focus = dev.global_position
		var horiz := Vector3(m[1].x, 0, m[1].z)
		_cam_dir = (horiz.normalized() if horiz.length() > 0.2 else Vector3(0, 0, 1)) + Vector3(0.45, 0.35, 0.6)
		_cam_dir = _cam_dir.normalized()
		_cam_dist = 2.6 * sc
		Hardware.assemble(dev, 1.8, 0.5)
		_sparks(dev.global_position)
	else:
		var dev := Hardware.build("consumable", 1, hero.team)
		world.add_child(dev)
		dev.position = Vector3(0, 0.4, 1.6)
		_focus = dev.position
		_cam_dir = Vector3(0.5, 0.4, 1.0).normalized()
		_cam_dist = 3.0
		Hardware.assemble(dev, 1.2, 0.45)
	_orbit = -0.35
	_t = 0.0
	visible = true
	modulate.a = 0.0
	scale = Vector2(0.9, 0.9)
	pivot_offset = size * 0.5
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS


func _rebuild_mech(hero) -> void:
	var model_name: String = hero.spec.model
	if _mech and _mech_model == model_name:
		_copy_material(hero)
		return
	if _mech:
		_mech.queue_free()
	_mech_model = model_name
	# Automaton heroes (rig "robot") come from assets/robots/*.glb and size themselves in the rig;
	# mirror the live model's scale instead of the mech pack's.
	var rig_kind: String = hero.spec.get("rig", "")
	var is_robot: bool = rig_kind == "robot"
	var path := ("res://assets/robots/%s.glb" if is_robot else "res://assets/mechs/%s.fbx") % model_name
	if rig_kind == "custom":
		path = "res://assets/mechs/%s.glb" % model_name
	var scene := load(path) as PackedScene
	if scene == null:
		_mech = null
		_mech_model = ""
		return
	_mech = scene.instantiate()
	_mech.scale = hero.model.scale if rig_kind != "" else Vector3.ONE * hero._model_scale
	world.add_child(_mech)
	_copy_material(hero)
	var ap: AnimationPlayer = _mech.find_children("*", "AnimationPlayer", true, false)[0]
	for n in ["Idle", "Idle_Holding"]:
		if ap.has_animation(n):
			ap.get_animation(n).loop_mode = Animation.LOOP_LINEAR
			ap.play(n)
			break


func _copy_material(hero) -> void:
	if _mech == null:
		return
	# Match meshes by name so multi-material rigs (automaton head glass, body, trim) keep every
	# surface override; single-material mechs fall back to the first override found.
	var by_name := {}
	var src: Material = null
	for mi in hero.model.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		by_name[m.name] = m
		if src == null and m.material_override:
			src = m.material_override
	for mi in _mech.find_children("*", "MeshInstance3D", true, false):
		var dst := mi as MeshInstance3D
		var live: MeshInstance3D = by_name.get(dst.name)
		if live:
			dst.material_override = live.material_override
			for k in mini(live.get_surface_override_material_count(), dst.get_surface_override_material_count()):
				dst.set_surface_override_material(k, live.get_surface_override_material(k))
			dst.scale = live.scale
		else:
			dst.material_override = src


func _sparks(at: Vector3) -> void:
	var p := CPUParticles3D.new()
	p.amount = 40
	p.one_shot = true
	p.explosiveness = 0.85
	p.lifetime = 0.7
	p.direction = Vector3.UP
	p.spread = 180.0
	p.initial_velocity_min = 2.0
	p.initial_velocity_max = 6.0
	p.gravity = Vector3(0, -9, 0)
	p.scale_amount_min = 0.03
	p.scale_amount_max = 0.07
	var m := SphereMesh.new()
	m.radius = 0.5
	m.height = 1.0
	m.radial_segments = 4
	m.rings = 2
	p.mesh = m
	p.material_override = Steam.glow(Color(1.0, 0.7, 0.3), 8.0)
	p.position = at
	world.add_child(p)
	p.emitting = true
	get_tree().create_timer(0.35).timeout.connect(func():
		if is_instance_valid(p):
			p.restart())
	get_tree().create_timer(2.0).timeout.connect(p.queue_free)


func _process(delta: float) -> void:
	if _t < 0.0:
		return
	_t += delta
	_orbit += delta * 0.35
	var d := _cam_dir.rotated(Vector3.UP, _orbit)
	cam.position = _focus + d * _cam_dist
	cam.look_at(_focus, Vector3.UP)
	var fade_in := clampf(_t / 0.2, 0.0, 1.0)
	var fade_out := clampf((3.0 - _t) / 0.4, 0.0, 1.0)
	modulate.a = minf(fade_in, fade_out)
	var s := lerpf(0.9, 1.0, ease(fade_in, 0.3))
	scale = Vector2(s, s)
	if _t >= 3.0:
		_t = -1.0
		visible = false
		vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
