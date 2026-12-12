extends SceneTree
# Print skeleton bone names + rest heights for each mech, to know where to attach platform parts.

func _chain(n: Node, top: Node) -> Transform3D:
	var t := Transform3D()
	var c := n
	while c and c != top:
		if c is Node3D:
			t = (c as Node3D).transform * t
		c = c.get_parent()
	return t

func _initialize() -> void:
	for m in ["Stan", "Leela", "Mike", "George"]:
		var n: Node3D = load("res://assets/mechs/%s.fbx" % m).instantiate()
		var sk: Skeleton3D = n.find_children("*", "Skeleton3D", true, false)[0]
		var st := _chain(sk, n)
		var out := []
		for b in sk.get_bone_count():
			var g := st * sk.get_bone_global_rest(b)
			out.append("%s(%.1f,%.1f,%.1f)" % [sk.get_bone_name(b), g.origin.x, g.origin.y, g.origin.z])
		print(m, ": ", ", ".join(out))
		n.free()
	quit()
