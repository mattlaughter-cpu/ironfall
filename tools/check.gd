extends SceneTree
# Parse-check every gameplay script; prints only failures.

func _initialize() -> void:
	var bad := 0
	for f in DirAccess.get_files_at("res://scripts"):
		if f.ends_with(".gd"):
			var s = load("res://scripts/" + f)
			if s == null or not (s as GDScript).can_instantiate():
				print("FAIL ", f)
				bad += 1
	print("checked, failures: ", bad)
	quit()
