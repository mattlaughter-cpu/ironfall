extends Node3D
# Debug: spawn Deadeye, let it animate, print rifle + arm bone directions.
const HeroScript = preload("res://scripts/hero.gd")
var h
var fx = null
var time := 0.0

func get_world_nav() -> RID:
	return get_world_3d().navigation_map

func _ready() -> void:
	h = HeroScript.new()
	h.setup_hero("deadeye", 0, self)
	add_child(h)
	h.facing = 0.0
	h.model.rotation.y = 0.0
	await get_tree().create_timer(0.5).timeout
	var r = h.rig
	print("model scale ", h.model.scale, " model basis ", h.model.global_transform.basis)
	print("rifle basis z ", r.rifle.global_transform.basis.z, " pos ", r.rifle.global_position, " muzzle ", r.muzzle_pos())
	var sk: Skeleton3D = r.skeleton
	print("skeleton global basis ", sk.global_transform.basis)
	for b in ["Body", "Torso_2", "Head_2", "Shoulder.R", "UpperArm.R", "LowerArm.R", "Palm2.R", "UpperArm.L", "LowerArm.L", "Palm2.L"]:
		var bi := sk.find_bone(b)
		var gp := sk.global_transform * sk.get_bone_global_pose(bi)
		print("%-11s pos=%s  y_dir=%s" % [b, str(gp.origin.snapped(Vector3.ONE * 0.01)), str(gp.basis.y.normalized().snapped(Vector3.ONE * 0.01))])
	print("hand_r ", r.hand_r, " hand_l ", r.hand_l, " rifle ", r.rifle.global_position, " muzzle ", r.muzzle_pos())
	get_tree().quit()
