extends SceneTree
# Asset probe: real size of mechs (via skeleton bones, local transform chain) and materials.

func _chain(n: Node, top: Node) -> Transform3D:
	var t := Transform3D()
	var c := n
	while c and c != top:
		if c is Node3D:
			t = (c as Node3D).transform * t
		c = c.get_parent()
	return t

func _initialize() -> void:
	for p in ["res://assets/mechs/George.fbx", "res://assets/mechs/Leela.fbx", "res://assets/mechs/Mike.fbx", "res://assets/mechs/Stan.fbx"]:
		var n: Node3D = load(p).instantiate()
		var sk: Skeleton3D = n.find_children("*", "Skeleton3D", true, false)[0]
		var st := _chain(sk, n)
		var lo := Vector3(INF, INF, INF)
		var hi := -lo
		for b in sk.get_bone_count():
			var g := st * sk.get_bone_global_rest(b)
			lo = lo.min(g.origin)
			hi = hi.max(g.origin)
		var mi: MeshInstance3D = n.find_children("*", "MeshInstance3D", true, false)[0]
		print(p.get_file(), " bones=", sk.get_bone_count(), " lo=", lo, " hi=", hi, " skel_xf_scale=", st.basis.get_scale())
		for s in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(s)
			var tex = m.albedo_texture if m is BaseMaterial3D else null
			print("   surf ", s, " ", m.get_class() if m else "null", " tex=", tex.resource_path if tex else "none")
		n.free()
	for p in ["res://assets/city/commercial/building-a.glb", "res://assets/city/roads/road-straight.glb"]:
		var b: Node = load(p).instantiate()
		var bm: MeshInstance3D = b if b is MeshInstance3D else b.find_children("*", "MeshInstance3D", true, false)[0]
		for s in bm.mesh.get_surface_count():
			var m := bm.mesh.surface_get_material(s)
			print(p.get_file(), " surf ", s, " ", m, " tex=", (m.albedo_texture.resource_path if m is BaseMaterial3D and m.albedo_texture else "none"))
		b.free()
	quit()
