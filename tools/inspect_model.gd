extends SceneTree
# Inspect a model: skeleton bones, meshes/materials, animations and bounds.
func _init() -> void:
	var path: String = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() > 0 else "res://assets/robots/RobotExpressive.glb"
	var m: Node3D = load(path).instantiate()
	root.add_child(m)
	for sk in m.find_children("*", "Skeleton3D", true, false):
		var names := []
		for i in sk.get_bone_count():
			names.append(sk.get_bone_name(i))
		print("SKELETON ", sk.name, " bones=", names)
		for b in ["Head", "Hand.R", "HandR", "Palm2R", "ShoulderR", "Torso", "Body", "Chest"]:
			var bi: int = sk.find_bone(b)
			if bi >= 0:
				print("  rest ", b, " ", sk.get_bone_global_rest(bi).origin)
	for mi in m.find_children("*", "MeshInstance3D", true, false):
		var mats := []
		for s in mi.mesh.get_surface_count():
			var mat = mi.mesh.surface_get_material(s)
			mats.append(str(mat.resource_name if mat else "-") + ("/" + str(mat.albedo_color) if mat is BaseMaterial3D else ""))
		print("MESH ", mi.name, " aabb=", mi.get_aabb(), " mats=", mats, " parent=", mi.get_parent().name)
	for ap in m.find_children("*", "AnimationPlayer", true, false):
		var a := []
		for n in ap.get_animation_list():
			a.append("%s(%.2f)" % [n, ap.get_animation(n).length])
		print("ANIMS ", a)
	quit()
