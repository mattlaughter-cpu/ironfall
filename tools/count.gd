extends SceneTree
# Count ruin placement + nav mesh polys.
const MapScript = preload("res://scripts/map.gd")

func _initialize() -> void:
	var map := MapScript.new()
	map.rng.seed = 1337
	map._layout()
	var placed := 0
	var rejected := {"lane": 0, "canal": 0, "base": 0, "camp": 0, "struct": 0, "rng": 0}
	var x := -104.0
	while x <= 104.0:
		var z := -104.0
		while z <= 104.0:
			var p := Vector2(x, z)
			var why := ""
			if map.dist_to_lanes(p) < 5.5 + 6.5: why = "lane"
			elif map.dist_to_canal(p) < 13.5: why = "canal"
			else:
				for c in map.camp_spots:
					if p.distance_to(Vector2(c.pos.x, c.pos.z)) < 16.0: why = "camp"
				for s in map.structure_spots:
					if p.distance_to(Vector2(s.pos.x, s.pos.z)) < 15.5: why = "struct"
				for t in [0, 1]:
					var bc: Vector3 = map.base_center(t)
					if p.distance_to(Vector2(bc.x, bc.z)) < 40.5: why = "base"
			if why == "":
				placed += 1
			else:
				rejected[why] += 1
			z += 15.0
		x += 15.0
	print("placed=", placed, " rejected=", rejected)
	quit()
