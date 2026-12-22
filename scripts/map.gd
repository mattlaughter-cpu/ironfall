extends Node3D
## Builds the war-torn city battlefield: ground, old-road lanes, canal river, team bases,
## ruined blocks (the jungle), wrecks, rubble, craters, fires and the navigation mesh.
## Also owns the layout every other system reads: lane waypoints, structure and camp spots.

const D = preload("res://scripts/data.gd")

const RUIN_SHADER := preload("res://shaders/ruin.gdshader")
const GROUND_SHADER := preload("res://shaders/ground.gdshader")
const ROAD_SHADER := preload("res://shaders/road.gdshader")
const ALLEY_SHADER := preload("res://shaders/alley.gdshader")
const WATER_SHADER := preload("res://shaders/water.gdshader")
const Garage = preload("res://scripts/garage.gd")
const EMBANKMENT_SHADER := preload("res://shaders/embankment.gdshader")
const FIRE_SHADER := preload("res://shaders/fire.gdshader")
const SMOKE_SHADER := preload("res://shaders/smoke.gdshader")
const RUBBLE_SHADER := preload("res://shaders/rubble.gdshader")
const Tex := preload("res://scripts/tex.gd")
const Debris := preload("res://scripts/debris.gd")
const Steam = preload("res://scripts/steam.gd")
const Vic = preload("res://scripts/victorian.gd")
const Gates = preload("res://scripts/gates.gd")

const BUILDING_SCALE := 7.6
const COMMERCIAL := ["building-a", "building-b", "building-c", "building-d", "building-e", "building-f", "building-g", "building-h", "building-i", "building-j", "building-k", "building-l", "building-m", "building-n", "low-detail-building-a", "low-detail-building-c", "low-detail-building-e", "low-detail-building-wide-a", "low-detail-building-wide-b"]
const SKYSCRAPERS := ["building-skyscraper-a", "building-skyscraper-b", "building-skyscraper-c", "building-skyscraper-d", "building-skyscraper-e"]
const INDUSTRIAL := ["building-a", "building-b", "building-c", "building-d", "building-e", "building-f", "building-g", "building-h", "building-i", "building-j", "building-k", "building-l", "building-m", "building-n", "building-o", "building-p", "building-q", "building-r", "building-s", "building-t"]
const CARS := ["sedan", "suv", "taxi", "police", "van", "truck", "hatchback-sports", "delivery", "ambulance", "firetruck", "garbage-truck", "sedan-sports", "suv-luxury", "truck-flat"]
const DEBRIS := ["debris-plate-a", "debris-plate-b", "debris-plate-a"]
const STREET_PROPS := ["construction-barrier", "construction-fence"]

## Lane waypoints from the blue base to the red nexus (red walks them reversed).
var lanes := {}
## [{team, kind, lane, pos}]
var structure_spots: Array = []
## [{type, pos}]
var camp_spots: Array = []
var streets: Array = []
var fountains := [Vector3(-104, 0, 104), Vector3(104, 0, -104)]
var nav_region: NavigationRegion3D
var static_root: Node3D
var fire_lights: Array = []
var flicker_lights: Array = []
var anim: Array = []   # Victorian animated bits: {node, kind, speed}
var gate_built: Array = []   # lane-gate records from Gates.build_into, used by scripts/gates.gd

var rng := RandomNumberGenerator.new()
var _ruin_cache := {}
var _blocked: Array = []   # [Rect2] footprints already used (xz)


func build(seed_value: int = 1337) -> void:
	rng.seed = seed_value
	_layout()
	nav_region = NavigationRegion3D.new()
	nav_region.name = "Nav"
	add_child(nav_region)
	static_root = Node3D.new()
	static_root.name = "Static"
	nav_region.add_child(static_root)
	_ground()
	_island()
	_roads()
	_canal()
	_bases()
	_base_walls()
	_ruins()
	_skyline()
	_wrecks_and_props()
	_dead_mechs()
	_rubble()
	print("debris clusters: ", Debris.build(self))
	_craters()
	_fires()
	_steamworks()
	_symmetrize()
	_bounds()
	_structure_footprints()
	_bake_nav()


# ---------------------------------------------------------------------------------------------
# Layout
# ---------------------------------------------------------------------------------------------

func mirror(p: Vector3) -> Vector3:
	return Vector3(-p.x, p.y, -p.z)


func _layout() -> void:
	# Top/bot default to the canal-cut (short) route; the far L-corners stay as extra streets.
	lanes = {
		"top": [Vector3(-92, 0, 80), Vector3(-92, 0, -8), Vector3(-92, 0, -52), Vector3(-52, 0, -92), Vector3(80, 0, -92), Vector3(96, 0, -96)],
		"mid": [Vector3(-78, 0, 78), Vector3(78, 0, -78), Vector3(96, 0, -96)],
		"bot": [Vector3(-80, 0, 92), Vector3(8, 0, 92), Vector3(52, 0, 92), Vector3(92, 0, 52), Vector3(92, 0, -80), Vector3(96, 0, -96)],
	}
	var blue := [
		{"kind": "outer", "lane": "top", "pos": Vector3(-92, 0, -28)},
		{"kind": "inner", "lane": "top", "pos": Vector3(-92, 0, 22)},
		{"kind": "base", "lane": "top", "pos": Vector3(-92, 0, 60)},
		{"kind": "inhib", "lane": "top", "pos": Vector3(-92, 0, 71)},
		{"kind": "outer", "lane": "mid", "pos": Vector3(-24, 0, 24)},
		{"kind": "inner", "lane": "mid", "pos": Vector3(-44, 0, 44)},
		{"kind": "base", "lane": "mid", "pos": Vector3(-63, 0, 63)},
		{"kind": "inhib", "lane": "mid", "pos": Vector3(-71, 0, 71)},
		{"kind": "outer", "lane": "bot", "pos": Vector3(28, 0, 92)},
		{"kind": "inner", "lane": "bot", "pos": Vector3(-22, 0, 92)},
		{"kind": "base", "lane": "bot", "pos": Vector3(-60, 0, 92)},
		{"kind": "inhib", "lane": "bot", "pos": Vector3(-71, 0, 92)},
		{"kind": "nexus_t", "lane": "", "pos": Vector3(-85, 0, 91)},
		{"kind": "nexus_t", "lane": "", "pos": Vector3(-91, 0, 85)},
		{"kind": "nexus", "lane": "", "pos": Vector3(-96, 0, 96)},
	]
	structure_spots.clear()
	for s in blue:
		var b: Dictionary = s.duplicate()
		b["team"] = D.TEAM_BLUE
		structure_spots.append(b)
		var r: Dictionary = s.duplicate()
		r["team"] = D.TEAM_RED
		r["pos"] = mirror(s.pos)
		# Blue's top side mirrors onto red's bot side and vice versa.
		r["lane"] = {"top": "bot", "bot": "top"}.get(s.lane, s.lane)
		structure_spots.append(r)
	var blue_camps := [
		{"type": "buff", "pos": Vector3(-58, 0, 12)},
		{"type": "scrap", "pos": Vector3(-40, 0, -8)},
		{"type": "sentry", "pos": Vector3(-68, 0, -34)},
		{"type": "buff", "pos": Vector3(-12, 0, 58)},
		{"type": "scrap", "pos": Vector3(8, 0, 40)},
		{"type": "sentry", "pos": Vector3(34, 0, 68)},
	]
	camp_spots.clear()
	for c in blue_camps:
		camp_spots.append(c)
		camp_spots.append({"type": c.type, "pos": mirror(c.pos)})
	camp_spots.append({"type": "boss", "pos": Vector3(-44, 0, -44)})
	camp_spots.append({"type": "boss", "pos": Vector3(44, 0, 44)})
	# Crumbling side streets through the jungle (blue half, mirrored for red).
	var blue_streets := [
		[Vector3(-92, 0, -8), Vector3(-52, 0, -8)], [Vector3(-52, 0, -8), Vector3(-30, 0, -30)],
		[Vector3(8, 0, 92), Vector3(8, 0, 52)], [Vector3(8, 0, 52), Vector3(30, 0, 30)],
		[Vector3(-70, 0, 34), Vector3(-34, 0, 34)], [Vector3(-34, 0, 70), Vector3(-34, 0, 34)],
	]
	# Side streets out of the two narrow passages in the base wall, onto the jungle streets.
	blue_streets.append([wall_point(D.TEAM_BLUE, 22.5, WALL_R - 5.0), Vector3(-34, 0, 70)])
	blue_streets.append([wall_point(D.TEAM_BLUE, 67.5, WALL_R - 5.0), Vector3(-70, 0, 34)])
	streets.clear()
	for s in blue_streets:
		streets.append(s)
		streets.append([mirror(s[0]), mirror(s[1])])
	# Corner-cut shortcuts (top and bot lane elbows). Mirrored already inside Gates.streets().
	for s in Gates.streets():
		streets.append(s)
	# The old far L-corners stay walkable as the long optional route.
	for s in [
		[Vector3(-92, 0, -52), Vector3(-92, 0, -92)],
		[Vector3(-92, 0, -92), Vector3(-52, 0, -92)],
		[Vector3(52, 0, 92), Vector3(92, 0, 92)],
		[Vector3(92, 0, 92), Vector3(92, 0, 52)],
	]:
		streets.append(s)


func lane_path(lane: String, team: int) -> Array:
	var pts: Array = lanes[lane].duplicate()
	if team == D.TEAM_RED:
		pts.reverse()
		pts.pop_front()
		pts.append(Vector3(-96, 0, 96))
	return pts


# --- Base curtain walls -------------------------------------------------------------------------
## Each base sits in a walled courtyard. Openings are angles (degrees) round the base centre, from
## its bot-lane direction (0) to its top-lane direction (90), with widths: wide gates where the
## three lanes run in, and two narrow passages onto the side streets, so bots can leave and come
## home by more than the lanes.
const WALL_R := 50.0
const WALL_GATES := [[0.0, 15.0, true], [22.5, 7.5, false], [45.0, 15.0, true], [67.5, 7.5, false], [90.0, 15.0, true]]


func wall_dir(team: int, deg: float) -> Vector3:
	var a := deg_to_rad(deg)
	var d := Vector3(cos(a), 0, -sin(a))
	return d if team == D.TEAM_BLUE else -d


func wall_point(team: int, deg: float, r: float = WALL_R) -> Vector3:
	return base_center(team) + wall_dir(team, deg) * r


func _wall_limit(team: int, sgn: float) -> float:
	var deg := 0.0 if sgn < 0.0 else 90.0
	for i in 200:
		deg += sgn * 0.5
		var p := wall_point(team, deg)
		if absf(p.x) > D.MAP_HALF + 1.5 or absf(p.z) > D.MAP_HALF + 1.5:
			break
	return deg


func _base_walls() -> void:
	var brick := Vic.facade(0, 0.0, 0.25, 0.0)
	var stone := Vic.facade(3, 0.0, 0.15)
	var roof := Vic.facade(2, 0.0, 0.1)
	var iron := Steam.iron(1.0)
	var brass := Steam.brass(1.0)
	var copper := Steam.copper(0.0)
	for team in [D.TEAM_BLUE, D.TEAM_RED]:
		var col: Color = D.TEAM_COLORS[team]
		var group := Node3D.new()
		group.name = "BaseWall%d" % team
		group.set_meta("team", team)
		add_child(group)
		var spans: Array = []
		var prev := _wall_limit(team, -1.0)
		for g in WALL_GATES:
			var half := rad_to_deg(float(g[1]) * 0.5 / WALL_R)
			spans.append([prev, float(g[0]) - half])
			prev = float(g[0]) + half
		spans.append([prev, _wall_limit(team, 1.0)])
		for sp in spans:
			_wall_span(group, team, sp[0], sp[1], brick, stone, iron, brass, copper)
		for g in WALL_GATES:
			var half := rad_to_deg(float(g[1]) * 0.5 / WALL_R)
			_wall_gate(group, team, float(g[0]), half, bool(g[2]), col, stone, roof, iron, brass)
		_merge_static(group)


## A run of curtain wall between two openings: stone plinth, brick body with a stone string
## course and coping, crenellations on the outer edge, buttresses with brass caps, and a copper
## steam main with flanges along the inner face.
func _wall_span(group: Node3D, team: int, a0: float, a1: float, brick: Material, stone: Material, iron: Material, brass: Material, copper: Material) -> void:
	var arc := deg_to_rad(absf(a1 - a0)) * WALL_R
	if arc < 0.5:
		return
	var n := maxi(1, int(ceil(arc / 3.6)))
	var bc := base_center(team)
	for i in n:
		var da := lerpf(a0, a1, float(i) / n)
		var db := lerpf(a0, a1, float(i + 1) / n)
		var p0 := wall_point(team, da)
		var p1 := wall_point(team, db)
		var mid := (p0 + p1) * 0.5
		var dv := p1 - p0
		var L := dv.length()
		var yaw := atan2(-dv.z, dv.x)
		var out := (mid - bc).normalized()
		var lz := Vector3(sin(yaw), 0, cos(yaw))
		var s := signf(out.dot(lz))
		var piece := Node3D.new()
		piece.position = mid
		piece.rotation.y = yaw
		group.add_child(piece)
		Steam.box(piece, Vector3(L + 0.06, 0.9, 2.0), Vector3(0, 0.45, 0), stone)
		Steam.box(piece, Vector3(L + 0.04, 3.0, 1.4), Vector3(0, 2.4, 0), brick)
		Steam.box(piece, Vector3(L + 0.06, 0.22, 1.58), Vector3(0, 3.05, 0), stone)
		Steam.box(piece, Vector3(L + 0.06, 0.3, 1.7), Vector3(0, 4.05, 0), stone)
		var m := maxi(1, int(L / 1.5))
		for k in m:
			var x := (float(k) + 0.5) / m * L - L * 0.5
			Steam.box(piece, Vector3(0.8, 0.75, 0.42), Vector3(x, 4.57, s * 0.62), stone)
		# Steam main along the courtyard face.
		Steam.box(piece, Vector3(0.12, 0.3, 0.3), Vector3(-L * 0.25, 1.6, -s * 0.85), iron)
		Steam.box(piece, Vector3(0.12, 0.3, 0.3), Vector3(L * 0.25, 1.6, -s * 0.85), iron)
		add_box_collider(mid + Vector3(0, 2.2, 0), Vector3(L, 4.4, 2.0), yaw)
		if i % 3 == 1 or n == 1:
			# Buttress on the outer face with a brass-capped pier on the wall top.
			Steam.box(piece, Vector3(1.5, 4.2, 1.1), Vector3(0, 2.1, s * 1.15), stone)
			Steam.box(piece, Vector3(1.7, 0.35, 1.3), Vector3(0, 4.3, s * 1.15), stone)
			Steam.box(piece, Vector3(1.2, 0.7, 1.2), Vector3(0, 4.7, 0), stone)
			Steam.sphere(piece, 0.42, Vector3(0, 5.3, 0), brass)
			Steam.cyl(piece, 0.18, 0.5, Vector3(0, 5.75, 0), brass, 10, 0.02)
	# One continuous copper pipe per span (follows the chords, flanged).
	var r_in := WALL_R - 0.95
	var pts: Array = []
	for i in n + 1:
		pts.append(wall_point(team, lerpf(a0, a1, float(i) / n), r_in) + Vector3(0, 1.6, 0))
	for i in n:
		Steam.pipe(group, pts[i], pts[i + 1], 0.13, copper, brass)


## Gatehouse at an opening. Lane gates get round towers with conical tile roofs, team banners, an
## iron girder arch carrying a slowly turning brass gear, and a team-coloured lamp. Side passages
## get square stone piers with a lintel and keystone.
func _wall_gate(group: Node3D, team: int, deg: float, half: float, lane: bool, col: Color, stone: Material, roof: Material, iron: Material, brass: Material) -> void:
	var bc := base_center(team)
	var o := wall_dir(team, deg)
	var ends := [wall_point(team, deg - half - (1.6 if lane else 0.6)), wall_point(team, deg + half + (1.6 if lane else 0.6))]
	var banner := Steam.metal(col.darkened(0.25), 0.0, 0.35, 0.0, 0.5)
	for e in ends:
		var p: Vector3 = e
		if lane:
			Steam.cyl(group, 2.1, 1.0, p + Vector3(0, 0.5, 0), stone, 16, 2.0)
			Steam.cyl(group, 1.85, 6.4, p + Vector3(0, 3.2, 0), stone, 16)
			Steam.cyl(group, 1.95, 0.3, p + Vector3(0, 5.2, 0), brass, 16)
			Steam.cyl(group, 2.2, 0.35, p + Vector3(0, 6.55, 0), stone, 16)
			Steam.cyl(group, 2.3, 2.8, p + Vector3(0, 8.1, 0), roof, 16, 0.05)
			Steam.sphere(group, 0.3, p + Vector3(0, 9.65, 0), brass)
			Steam.cyl(group, 0.07, 1.2, p + Vector3(0, 10.3, 0), iron, 6)
			# Team banner hanging on the outer face.
			var bn := Steam.box(group, Vector3(0.06, 2.4, 1.1), p + o * 1.92 + Vector3(0, 3.6, 0), banner)
			bn.rotation.y = atan2(o.x, o.z) + PI * 0.5
			Steam.box(group, Vector3(0.1, 0.1, 1.4), p + o * 1.95 + Vector3(0, 4.85, 0), brass).rotation.y = bn.rotation.y
			add_box_collider(p + Vector3(0, 2.0, 0), Vector3(3.8, 4.0, 3.8))
		else:
			Steam.box(group, Vector3(1.8, 0.9, 2.2), p + Vector3(0, 0.45, 0), stone)
			Steam.box(group, Vector3(1.5, 4.6, 1.9), p + Vector3(0, 2.75, 0), stone)
			Steam.box(group, Vector3(1.8, 0.3, 2.2), p + Vector3(0, 5.15, 0), stone)
			Steam.sphere(group, 0.4, p + Vector3(0, 5.7, 0), brass)
			add_box_collider(p + Vector3(0, 2.2, 0), Vector3(1.8, 4.4, 2.2))
	var a: Vector3 = ends[0]
	var b: Vector3 = ends[1]
	var mid := (a + b) * 0.5
	var dv := b - a
	var yaw := atan2(-dv.z, dv.x)
	if lane:
		var g1 := Steam.box(group, Vector3(dv.length(), 0.45, 0.5), mid + Vector3(0, 6.6, 0), iron)
		g1.rotation.y = yaw
		var g2 := Steam.box(group, Vector3(dv.length(), 0.2, 0.7), mid + Vector3(0, 6.95, 0), iron)
		g2.rotation.y = yaw
		# Lattice diagonals under the girder.
		for k in 8:
			var t := (float(k) + 0.5) / 8.0
			var d := Steam.box(group, Vector3(0.12, 0.9, 0.12), a.lerp(b, t) + Vector3(0, 6.1, 0), iron)
			d.rotation = Vector3(0, yaw, 0.6 if k % 2 == 0 else -0.6)
		# The gear turns (outside the merged group so it can be animated).
		var gr := Steam.gear(self, mid + Vector3(0, 7.2, 0), Vector3.ZERO, 1.3, brass, 14)
		gr.basis = Basis(Vector3.UP, o, Vector3.UP.cross(o))
		gr.set_meta("team", team)
		anim.append({"node": gr, "kind": "spin_y", "speed": 0.35 if team == D.TEAM_BLUE else -0.35})
		var lamp := Steam.sphere(group, 0.32, mid + Vector3(0, 5.95, 0), Steam.glow(col, 4.0))
		lamp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var light := OmniLight3D.new()
		light.light_color = col
		light.light_energy = 1.6
		light.omni_range = 11.0
		light.position = mid + Vector3(0, 5.2, 0)
		light.set_meta("team", team)
		add_child(light)
	else:
		var li := Steam.box(group, Vector3(dv.length() + 0.4, 0.55, 1.9), mid + Vector3(0, 4.45, 0), stone)
		li.rotation.y = yaw
		var ks := Steam.box(group, Vector3(0.5, 0.7, 2.0), mid + Vector3(0, 4.45, 0), brass)
		ks.rotation.y = yaw


## Merge every static mesh under `group` into one mesh per material (draw-call budget).
func _merge_static(group: Node3D) -> void:
	var by_mat := {}
	var victims: Array = []
	for node in group.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.material_override == null or mi.mesh == null:
			continue
		var xf := mi.transform
		var par := mi.get_parent()
		while par != group:
			xf = (par as Node3D).transform * xf
			par = par.get_parent()
		var m := mi.material_override
		if not by_mat.has(m):
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			by_mat[m] = st
		for si in mi.mesh.get_surface_count():
			(by_mat[m] as SurfaceTool).append_from(mi.mesh, si, xf)
		victims.append(mi)
	for v in victims:
		v.get_parent().remove_child(v)
		v.queue_free()
	for c in group.get_children():
		if c is Node3D and c.get_child_count() == 0 and not (c is MeshInstance3D):
			c.queue_free()
	for m in by_mat:
		var st: SurfaceTool = by_mat[m]
		var out := MeshInstance3D.new()
		out.mesh = st.commit()
		out.material_override = m
		group.add_child(out)


# --- Balance: make the battlefield point-symmetric ---------------------------------------------
## Lanes, bases, camps and streets are laid out mirrored, but the city around them (ruins, rubble,
## wrecks, props, lamps, fires, debris) is scattered by rng. This keeps everything generated on the
## blue half (z - x > 0), deletes the red half and puts a copy of the blue half there rotated 180°
## about the map centre, so both teams get exactly the same walls, cover and paths. Team-coloured
## pieces (meta "team") and moving airships (meta "nosym") are left alone; whole-map pieces that
## straddle the split (ground, lanes, canal) are symmetric by construction and kept; plain
## containers that straddle are opened up and handled child by child; MultiMeshes per instance.
func _symmetrize() -> void:
	var rot := Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO)
	var remap := {}
	var removed: Array = []
	var seen_mm := {}
	var stats := {"cloned": 0, "removed": 0, "kept": 0, "mm": 0}
	_sym_children(self, rot, remap, removed, seen_mm, stats)
	# Re-point the animated / flickering lists at the copies; drop entries of removed nodes.
	var gone := func(n) -> bool:
		if n == null or not is_instance_valid(n):
			return true
		for r in removed:
			if r == n or (r as Node).is_ancestor_of(n):
				return true
		return false
	var fl: Array = []
	for l in fire_lights:
		if not gone.call(l):
			fl.append(l)
			if remap.has(l):
				fl.append(remap[l])
	fire_lights = fl
	for key in [["flicker_lights", "light"], ["anim", "node"]]:
		var out: Array = []
		for e in get(key[0]):
			var n = e[key[1]]
			if gone.call(n):
				continue
			out.append(e)
			if remap.has(n):
				var c: Dictionary = (e as Dictionary).duplicate()
				c[key[1]] = remap[n]
				if c.has("phase"):
					c["phase"] = float(c["phase"]) + 1.3
				out.append(c)
		set(key[0], out)
	for r in removed:
		(r as Node).queue_free()
	print("symmetrize: ", stats)


func _sym_children(holder: Node, rot: Transform3D, remap: Dictionary, removed: Array, seen_mm: Dictionary, stats: Dictionary) -> void:
	for n in holder.get_children():
		if not (n is Node3D) or n == nav_region and holder != self:
			continue
		if n.has_meta("team") or n.has_meta("nosym"):
			continue
		if n is MultiMeshInstance3D:
			if not seen_mm.has((n as MultiMeshInstance3D).multimesh):
				seen_mm[(n as MultiMeshInstance3D).multimesh] = true
				_sym_multimesh(n, rot)
				stats.mm += 1
			continue
		var info := _sym_side(n)
		var side: int = info[0]
		if side == 0:
			var big: bool = info[2] >= 20.0
			var container: bool = n.get_child_count() > 0 and not (n is VisualInstance3D) and not (n is CollisionObject3D)
			if big and container:
				_sym_children(n, rot, remap, removed, seen_mm, stats)
				continue
			if big:
				stats.kept += 1
				continue
			# Small piece across the split (a ruin or mound on the line): side by its centre; ones
			# centred on the line itself are split by the other diagonal.
			var c: Vector3 = info[1]
			var d := c.z - c.x
			var e := -(c.x + c.z)
			side = 1 if d > 0.3 else (-1 if d < -0.3 else (1 if e > 0.3 else (-1 if e < -0.3 else 0)))
			if side == 0:
				stats.kept += 1
				continue
		if side < 0:
			holder.remove_child(n)
			removed.append(n)
			stats.removed += 1
		else:
			var c := (n as Node3D).duplicate() as Node3D
			holder.add_child(c)
			c.global_transform = rot * (n as Node3D).global_transform
			_sym_pair(n, c, remap)
			stats.cloned += 1


func _sym_pair(a: Node, b: Node, remap: Dictionary) -> void:
	remap[a] = b
	for i in mini(a.get_child_count(), b.get_child_count()):
		_sym_pair(a.get_child(i), b.get_child(i), remap)


## [side, centre, xz extent]: side +1 wholly on the blue half, -1 wholly on the red half, 0 across.
func _sym_side(n: Node3D) -> Array:
	var lo := INF
	var hi := -INF
	var found := false
	var bmin := Vector2(INF, INF)
	var bmax := Vector2(-INF, -INF)
	for v in [n] + n.find_children("*", "", true, false):
		var box := AABB()
		var xf: Transform3D
		if v is VisualInstance3D and not (v is Light3D):
			box = (v as VisualInstance3D).get_aabb()
			xf = (v as Node3D).global_transform
		elif v is CollisionShape3D and (v as CollisionShape3D).shape is BoxShape3D:
			var sz: Vector3 = ((v as CollisionShape3D).shape as BoxShape3D).size
			box = AABB(-sz * 0.5, sz)
			xf = (v as Node3D).global_transform
		elif v is Node3D and v.get_child_count() == 0:
			box = AABB(Vector3.ZERO, Vector3.ZERO)
			xf = (v as Node3D).global_transform
		else:
			continue
		found = true
		for k in 8:
			var c := xf * box.get_endpoint(k)
			lo = minf(lo, c.z - c.x)
			hi = maxf(hi, c.z - c.x)
			bmin = Vector2(minf(bmin.x, c.x), minf(bmin.y, c.z))
			bmax = Vector2(maxf(bmax.x, c.x), maxf(bmax.y, c.z))
	if not found:
		var p := n.global_position
		lo = p.z - p.x
		hi = lo
		bmin = Vector2(p.x, p.z)
		bmax = bmin
	var mid := (bmin + bmax) * 0.5
	var ext := maxf(bmax.x - bmin.x, bmax.y - bmin.y)
	var sd := 0
	if lo > 0.3:
		sd = 1
	elif hi < -0.3:
		sd = -1
	return [sd, Vector3(mid.x, 0, mid.y), ext]


func _sym_multimesh(mmi: MultiMeshInstance3D, rot: Transform3D) -> void:
	var mm := mmi.multimesh
	var gx := mmi.global_transform
	var inv := gx.affine_inverse()
	var xfs: Array[Transform3D] = []
	var cols: Array[Color] = []
	var cds: Array[Color] = []
	for i in mm.instance_count:
		var t := gx * mm.get_instance_transform(i)
		var d := t.origin.z - t.origin.x
		if d < -0.05:
			continue
		xfs.append(mm.get_instance_transform(i))
		if mm.use_colors:
			cols.append(mm.get_instance_color(i))
		if mm.use_custom_data:
			cds.append(mm.get_instance_custom_data(i))
		if d > 0.05:
			xfs.append(inv * rot * t)
			if mm.use_colors:
				cols.append(mm.get_instance_color(i))
			if mm.use_custom_data:
				cds.append(mm.get_instance_custom_data(i))
	mm.instance_count = 0
	mm.instance_count = xfs.size()
	for i in xfs.size():
		mm.set_instance_transform(i, xfs[i])
		if mm.use_colors:
			mm.set_instance_color(i, cols[i])
		if mm.use_custom_data:
			mm.set_instance_custom_data(i, cds[i])


func base_center(team: int) -> Vector3:
	return Vector3(-D.BASE, 0, D.BASE) if team == D.TEAM_BLUE else Vector3(D.BASE, 0, -D.BASE)


func dist_to_segment(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
	return p.distance_to(a + ab * t)


func dist_to_lanes(p: Vector2) -> float:
	var best := INF
	for lane in lanes.values():
		for i in lane.size() - 1:
			best = minf(best, dist_to_segment(p, Vector2(lane[i].x, lane[i].z), Vector2(lane[i + 1].x, lane[i + 1].z)))
	return best


# ---------------------------------------------------------------------------------------------
# Canal course: meanders across the +X+Z diagonal. t = distance along the diagonal (metres from
# the map centre), w(t) = sideways offset. w is odd (w(-t) = -w(t)) so the map stays point-
# symmetric. Knots keep it on the mid-lane bridge (t = 0), through both boss pits (t = ±62), clear
# of the scrap / sentry camps (|t| ≈ 34 / 72 at ±23 m) and straight where the outer lanes cross.
# ---------------------------------------------------------------------------------------------
const CANAL_KNOTS := [Vector2(0, 0), Vector2(18, 9.5), Vector2(38, 2.5), Vector2(51, -5.5), Vector2(62, 0), Vector2(77, 6.5), Vector2(96, -9.5), Vector2(112, -3.5), Vector2(124, 0), Vector2(170, 0)]
const CANAL_DIR := Vector2(0.70710678, 0.70710678)
const CANAL_SIDE := Vector2(-0.70710678, 0.70710678)
const CANAL_HALF := 141.5
## Where the channel visibly starts and ends: a brick outfall short of the outer corner streets.
const CANAL_END := 118.0


func canal_w(t: float) -> float:
	var a := absf(t)
	var sg := signf(t)
	var n := CANAL_KNOTS.size()
	for i in n - 1:
		var k0: Vector2 = CANAL_KNOTS[i]
		var k1: Vector2 = CANAL_KNOTS[i + 1]
		if a <= k1.x or i == n - 2:
			var km: Vector2 = CANAL_KNOTS[i - 1] if i > 0 else Vector2(-k1.x, -k1.y)
			var kp: Vector2 = CANAL_KNOTS[i + 2] if i + 2 < n else k1 + (k1 - k0)
			var m0 := (k1.y - km.y) / (k1.x - km.x)
			var m1 := (kp.y - k0.y) / (kp.x - k0.x)
			var h := k1.x - k0.x
			var u := clampf((a - k0.x) / h, 0.0, 1.0)
			var u2 := u * u
			var u3 := u2 * u
			var y := (2.0 * u3 - 3.0 * u2 + 1.0) * k0.y + (u3 - 2.0 * u2 + u) * h * m0 + (-2.0 * u3 + 3.0 * u2) * k1.y + (u3 - u2) * h * m1
			return y * sg
	return 0.0


func canal_point(t: float) -> Vector3:
	var p := CANAL_DIR * t + CANAL_SIDE * canal_w(t)
	return Vector3(p.x, 0, p.y)


func canal_tangent(t: float) -> Vector3:
	return (canal_point(t + 0.5) - canal_point(t - 0.5)).normalized()


## Unit vector across the canal (the old straight canal's `side` when the course is straight).
func canal_normal(t: float) -> Vector3:
	var d := canal_tangent(t)
	return Vector3(-d.z, 0, d.x)


func dist_to_canal(p: Vector2) -> float:
	var t := p.dot(CANAL_DIR)
	var sd := p.dot(CANAL_SIDE)
	var slope := (canal_w(t + 0.5) - canal_w(t - 0.5))
	return absf(sd - canal_w(t)) / sqrt(1.0 + slope * slope)


# ---------------------------------------------------------------------------------------------
# Materials / asset helpers
# ---------------------------------------------------------------------------------------------

var _ruin_mats := {}

func ruin_material(tex: Texture2D, wear: float, soot: float) -> ShaderMaterial:
	var key := "%s|%.2f|%.2f" % [tex.resource_path, wear, soot]
	if _ruin_mats.has(key):
		return _ruin_mats[key]
	var m := ShaderMaterial.new()
	m.shader = RUIN_SHADER
	m.set_shader_parameter("albedo_tex", tex)
	m.set_shader_parameter("wear", wear)
	m.set_shader_parameter("soot", soot)
	Tex.apply(m, "brk", "castle_brick_07")
	Tex.apply(m, "roof", "clay_roof_tiles_02")
	m.set_shader_parameter("stn_alb", Tex.tex("large_sandstone_blocks_01_diff"))
	m.set_shader_parameter("stn_nor", Tex.tex("large_sandstone_blocks_01_nor"))
	m.set_shader_parameter("det_alb", Tex.tex("concrete_debris_diff"))
	m.set_shader_parameter("det_nor", Tex.tex("concrete_debris_nor"))
	_ruin_mats[key] = m
	return m


func load_model(path: String) -> Node3D:
	if not _ruin_cache.has(path):
		_ruin_cache[path] = load(path)
	var scene: PackedScene = _ruin_cache[path]
	return scene.instantiate()


## Instance a Kenney model with the ruin shader applied. Returns [node, aabb_local].
func place_ruin(path: String, pos: Vector3, yaw: float, scale_f: float, wear: float, soot: float, cut_h: float, burnt: float = 0.0) -> Array:
	var node := load_model(path)
	node.position = pos
	node.rotation.y = yaw
	node.scale = Vector3.ONE * scale_f
	static_root.add_child(node)
	var aabb := AABB()
	var first := true
	for mi in _meshes(node):
		var src := mi.mesh.surface_get_material(0)
		var tex: Texture2D = src.albedo_texture if src is BaseMaterial3D else null
		if tex:
			mi.material_override = ruin_material(tex, wear, soot)
		mi.set_instance_shader_parameter("cut_h", cut_h)
		mi.set_instance_shader_parameter("cut_jag", 1.6 + rng.randf() * 1.8)
		mi.set_instance_shader_parameter("burnt", burnt)
		mi.set_instance_shader_parameter("seed", rng.randf() * 100.0)
		mi.set_instance_shader_parameter("victorian", 1.0 if burnt <= 0.0 else 0.0)
		mi.set_instance_shader_parameter("aristocrat", district(Vector2(pos.x, pos.z)))
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		var a := mi.get_aabb()
		if first:
			aabb = a
			first = false
		else:
			aabb = aabb.merge(a)
	return [node, aabb]


## 1 = grand aristocrat quarter (around the bases), 0 = industrial slum (mid map / far jungle).
func district(p: Vector2) -> float:
	var d := INF
	for t in [0, 1]:
		var bc: Vector3 = base_center(t)
		d = minf(d, p.distance_to(Vector2(bc.x, bc.z)))
	return clampf(1.0 - (d - 34.0) / 46.0, 0.0, 1.0)


func _meshes(n: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	if n is MeshInstance3D:
		out.append(n)
	for c in n.find_children("*", "MeshInstance3D", true, false):
		out.append(c)
	return out


func add_box_collider(center: Vector3, size: Vector3, yaw: float = 0.0) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	body.position = center
	body.rotation.y = yaw
	body.add_child(cs)
	static_root.add_child(body)


# ---------------------------------------------------------------------------------------------
# Ground, roads, canal, bases
# ---------------------------------------------------------------------------------------------


## The battlefield is a rock slab in the sky: a rim, a rough underside and foundations hanging off it.
func _island() -> void:
	var rock := Steam.metal(Color(0.16, 0.14, 0.12), 0.0, 0.92, 0.0, 0.0)
	var iron := Steam.iron(1.0)
	var slab := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 132.0
	cyl.bottom_radius = 104.0
	cyl.height = 16.0
	cyl.radial_segments = 48
	slab.mesh = cyl
	slab.material_override = rock
	slab.position = Vector3(0, -9.5, 0)
	slab.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(slab)
	var rng_i := RandomNumberGenerator.new()
	rng_i.seed = 4242
	for i in 36:
		var a := TAU * float(i) / 36.0
		var hang := MeshInstance3D.new()
		var box := BoxMesh.new()
		var h := rng_i.randf_range(4.0, 14.0)
		box.size = Vector3(rng_i.randf_range(3.0, 7.0), h, rng_i.randf_range(3.0, 6.0))
		hang.mesh = box
		hang.material_override = rock if i % 3 != 0 else iron
		var r := rng_i.randf_range(112.0, 126.0)
		hang.position = Vector3(cos(a) * r, -2.0 - h * 0.5, sin(a) * r)
		hang.rotation.y = a
		add_child(hang)
		if i % 4 == 0:
			Steam.steam(self, hang.position + Vector3(0, h * 0.35, 0), 0.8, 0.6, Vector3(0, 1.2, 0))
	# A bank of cloud under the slab, so the fly-in reads as open sky below the city.
	var cloud := GPUParticles3D.new()
	cloud.amount = 80
	cloud.lifetime = 16.0
	cloud.preprocess = 16.0
	cloud.visibility_aabb = AABB(Vector3(-160, -40, -160), Vector3(320, 50, 320))
	cloud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(120, 4, 120)
	pm.gravity = Vector3(0.4, 0, 0.15)
	pm.scale_min = 4.0
	pm.scale_max = 9.0
	cloud.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(6, 3)
	var qm := StandardMaterial3D.new()
	qm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	qm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	qm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	qm.albedo_color = Color(0.75, 0.78, 0.82, 0.35)
	q.material = qm
	cloud.draw_pass_1 = q
	cloud.position = Vector3(0, -22, 0)
	add_child(cloud)


func _ground() -> void:
	var mi := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(248, 248)
	plane.subdivide_width = 1
	plane.subdivide_depth = 1
	mi.mesh = plane
	var m := ShaderMaterial.new()
	m.shader = GROUND_SHADER
	m.set_shader_parameter("base_dist", D.BASE)
	m.set_shader_parameter("base_radius", WALL_R - 3.0)
	m.set_shader_parameter("blue_team", D.TEAM_COLORS[0])
	m.set_shader_parameter("red_team", D.TEAM_COLORS[1])
	Tex.apply(m, "con", "concrete_debris")
	Tex.apply(m, "mud", "brown_mud_rocks_01")
	Tex.apply(m, "flag", "large_sandstone_blocks_01")
	Tex.apply(m, "brk", "worn_brick_floor")
	Tex.apply(m, "irn", "metal_grate_rusty")
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	# Walkable floor collider for the nav bake + mouse picking.
	add_box_collider(Vector3(0, -0.5, 0), Vector3(240, 1.0, 240))


func _strip(a: Vector3, b: Vector3, width: float, y: float, mat: Material, extend: float = 0.0) -> MeshInstance3D:
	var dir := (b - a)
	dir.y = 0
	var length := dir.length()
	dir = dir.normalized()
	a -= dir * extend
	length += extend * 2.0
	var side := Vector3(-dir.z, 0, dir.x) * width * 0.5
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	var segs := maxi(1, int(length / 8.0))
	for i in segs:
		var t0 := float(i) / segs
		var t1 := float(i + 1) / segs
		var p0 := a + dir * length * t0
		var p1 := a + dir * length * t1
		var v := [p0 - side, p0 + side, p1 + side, p1 - side]
		var uv := [Vector2(0, length * t0), Vector2(1, length * t0), Vector2(1, length * t1), Vector2(0, length * t1)]
		for idx in [0, 2, 1, 0, 3, 2]:
			st.set_uv(uv[idx])
			st.add_vertex(v[idx] + Vector3(0, y, 0))
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	if mat is ShaderMaterial:
		(mat as ShaderMaterial).set_shader_parameter("road_length", length)
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


func _road_mat(seed_value: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = ROAD_SHADER
	m.set_shader_parameter("seed", seed_value)
	m.set_shader_parameter("road_width", D.ROAD_WIDTH)
	m.set_shader_parameter("road_length", 80.0)
	Tex.apply(m, "sett", "cobblestone_floor_04")
	Tex.apply(m, "mud", "brown_mud_rocks_01")
	return m


## Cut a polyline to the parts outside both base walls. Roads stop at the wall, they do not run
## on into the courtyard. Original vertices are kept so junction waypoints survive.
func _clip_outside_walls(pts: Array, r: float) -> Array:
	var centers: Array = [base_center(D.TEAM_BLUE), base_center(D.TEAM_RED)]
	var runs: Array = []
	var cur: Array = []
	for s in pts.size() - 1:
		var a: Vector3 = pts[s]
		var b: Vector3 = pts[s + 1]
		var ts: Array = [0.0, 1.0]
		var d := b - a
		d.y = 0.0
		for c in centers:
			var f: Vector3 = a - c
			f.y = 0.0
			var qa := d.dot(d)
			var qb := 2.0 * f.dot(d)
			var qc := f.dot(f) - r * r
			var disc := qb * qb - 4.0 * qa * qc
			if qa > 0.0001 and disc > 0.0:
				var sq := sqrt(disc)
				for t in [(-qb - sq) / (2.0 * qa), (-qb + sq) / (2.0 * qa)]:
					if t > 0.0001 and t < 0.9999:
						ts.append(t)
		ts.sort()
		for k in ts.size() - 1:
			var t0: float = ts[k]
			var t1: float = ts[k + 1]
			if t1 - t0 < 0.0001:
				continue
			var pa: Vector3 = a.lerp(b, t0)
			var pb: Vector3 = a.lerp(b, t1)
			var mid: Vector3 = a.lerp(b, (t0 + t1) * 0.5)
			var inside := false
			for c in centers:
				if Vector2(mid.x - c.x, mid.z - c.z).length() < r:
					inside = true
			if inside:
				if cur.size() >= 2:
					runs.append(cur)
				cur = []
			else:
				if cur.is_empty():
					cur.append(pa)
				cur.append(pb)
	if cur.size() >= 2:
		runs.append(cur)
	return runs


## A road section as one mitred ribbon: no overlapping rectangles, so bends are clean.
## UV.x across 0..1, UV.y metres along from the section start.
func _ribbon(pts: Array, width: float, y: float, mat: Material) -> MeshInstance3D:
	var n := pts.size()
	var left: Array = []
	var right: Array = []
	var cum: Array = [0.0]
	for i in n:
		var d_in: Vector3 = Vector3.ZERO
		var d_out: Vector3 = Vector3.ZERO
		if i > 0:
			d_in = (pts[i] - pts[i - 1]).normalized()
		if i < n - 1:
			d_out = (pts[i + 1] - pts[i]).normalized()
		if i == 0:
			d_in = d_out
		if i == n - 1:
			d_out = d_in
		var n_in := Vector3(-d_in.z, 0, d_in.x)
		var n_out := Vector3(-d_out.z, 0, d_out.x)
		var m := (n_in + n_out).normalized()
		var k := width * 0.5 / maxf(m.dot(n_in), 0.35)
		left.append(pts[i] - m * k)
		right.append(pts[i] + m * k)
		if i > 0:
			cum.append(float(cum[i - 1]) + pts[i].distance_to(pts[i - 1]))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	for i in n - 1:
		var v: Array = [left[i], right[i], right[i + 1], left[i + 1]]
		var uv: Array = [Vector2(0, cum[i]), Vector2(1, cum[i]), Vector2(1, cum[i + 1]), Vector2(0, cum[i + 1])]
		for idx in [0, 2, 1, 0, 3, 2]:
			st.set_uv(uv[idx])
			st.add_vertex(v[idx] + Vector3(0, y, 0))
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	if mat is ShaderMaterial:
		(mat as ShaderMaterial).set_shader_parameter("road_length", float(cum[n - 1]))
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


## Split a run where a lane waypoint sits on a straight line: those are side-street joins, so the
## rails and kerbs end cleanly there instead of crossing the mouth of the street.
func _split_at_junctions(run: Array) -> Array:
	var out: Array = []
	var cur: Array = [run[0]]
	for i in range(1, run.size() - 1):
		cur.append(run[i])
		var d0: Vector3 = (run[i] - run[i - 1]).normalized()
		var d1: Vector3 = (run[i + 1] - run[i]).normalized()
		if d0.dot(d1) > 0.999:
			out.append(cur)
			cur = [run[i]]
	cur.append(run[run.size() - 1])
	out.append(cur)
	return out


func _roads() -> void:
	var w := D.ROAD_WIDTH
	var wall_r := WALL_R - 0.9
	var i := 0
	for lane_name in lanes:
		var runs: Array = _clip_outside_walls(lanes[lane_name], wall_r)
		for run in runs:
			var subs: Array = _split_at_junctions(run)
			for si in subs.size():
				var sub: Array = subs[si]
				_ribbon(sub, w, 0.04, _road_mat(float(i) * 3.7))
				i += 1
				_section_curbs(sub, w, si == 0, si == subs.size() - 1)
	# Crumbling side streets through the jungle, linking lanes to the canal crossings.
	# Back-alleys rather than paved roads: ragged cobbles fading into the rubble. They stop at the
	# base wall too, and sit just under the lane so the overlap never z-fights.
	for s in streets:
		var runs2: Array = _clip_outside_walls([s[0], s[1]], wall_r)
		for run2 in runs2:
			var a: Vector3 = run2[0]
			var b: Vector3 = run2[run2.size() - 1]
			var dir := (b - a).normalized()
			var orig_a := a.distance_to(s[0]) < 0.05 or a.distance_to(s[1]) < 0.05
			var orig_b := b.distance_to(s[0]) < 0.05 or b.distance_to(s[1]) < 0.05
			if orig_a:
				a -= dir * 3.0
			if orig_b:
				b += dir * 3.0
			var am := ShaderMaterial.new()
			am.shader = ALLEY_SHADER
			am.set_shader_parameter("seed", rng.randf() * 50.0)
			Tex.apply(am, "cob", "cobblestone_floor_04")
			Tex.apply(am, "mud", "brown_mud_rocks_01")
			_strip(a, b, 9.0, 0.035, am, 0.0)


var _curb_mat: StandardMaterial3D

## Kerbstones for one mitred section. Inner side of a bend stops where the two kerb lines meet, the
## outer side runs on to the mitre point, so a bend has no gap and no pile-up.
func _section_curbs(sub: Array, w: float, first: bool, last: bool) -> void:
	var half := w * 0.5 + 0.3
	for j in sub.size() - 1:
		var a: Vector3 = sub[j]
		var b: Vector3 = sub[j + 1]
		var dir := (b - a).normalized()
		# insets per side [-side, +side] at the start and end of this segment
		var ins0: Array = [0.5, 0.5]
		var ins1: Array = [0.5, 0.5]
		if j == 0:
			var e := 0.5 if first else w * 0.65
			ins0 = [e, e]
		else:
			ins0 = _corner_insets(sub[j - 1], a, b, half)
		if j == sub.size() - 2:
			var e2 := 0.5 if last else w * 0.65
			ins1 = [e2, e2]
		else:
			ins1 = _corner_insets(a, b, sub[j + 2], half)
		_curbs(a, b, w, ins0, ins1)


## Per-side inset at a bend: +tan(turn/2)*half on the inner side, -that on the outer side.
func _corner_insets(p0: Vector3, v: Vector3, p1: Vector3, half: float) -> Array:
	var d0 := (v - p0).normalized()
	var d1 := (p1 - v).normalized()
	var n0 := Vector3(-d0.z, 0, d0.x)
	var turn := acos(clampf(d0.dot(d1), -1.0, 1.0))
	var k := tan(turn * 0.5) * half
	var inner_pos := d1.dot(n0) > 0.0     # bend toward +side: +side is the inner side
	var inner := k + 0.15
	var outer := -k + 0.15
	return [outer, inner] if inner_pos else [inner, outer]


func _curbs(a: Vector3, b: Vector3, w: float, ins0: Array, ins1: Array) -> void:
	if _curb_mat == null:
		# Dressed sandstone kerbstones (world triplanar so every block shows different grain).
		_curb_mat = StandardMaterial3D.new()
		_curb_mat.albedo_texture = Tex.tex("large_sandstone_blocks_01_diff")
		_curb_mat.albedo_color = Color(0.82, 0.76, 0.68)
		_curb_mat.normal_enabled = true
		_curb_mat.normal_texture = Tex.tex("large_sandstone_blocks_01_nor")
		_curb_mat.uv1_triplanar = true
		_curb_mat.uv1_world_triplanar = true
		_curb_mat.uv1_scale = Vector3.ONE / 2.6
		_curb_mat.roughness = 0.9
	var dir := (b - a).normalized()
	var side := Vector3(-dir.z, 0, dir.x)
	var length := a.distance_to(b)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var box := BoxMesh.new()
	box.size = Vector3(0.6, 0.28, 2.0)
	mm.mesh = box
	var xfs: Array[Transform3D] = []
	for si in 2:
		var sgn := -1.0 if si == 0 else 1.0
		var t: float = float(ins0[si])
		while t < length - float(ins1[si]):
			if rng.randf() >= 0.18:   # else: broken kerb
				var p: Vector3 = a + dir * t + side * sgn * (w * 0.5 + 0.3)
				var basis := Basis.looking_at(dir, Vector3.UP).rotated(Vector3.UP, rng.randf_range(-0.06, 0.06))
				basis = basis.rotated(dir, rng.randf_range(-0.05, 0.05))
				xfs.append(Transform3D(basis, p + Vector3(0, 0.1 + rng.randf_range(-0.08, 0.04), 0)))
			t += 2.05
	mm.instance_count = xfs.size()
	for k in xfs.size():
		mm.set_instance_transform(k, xfs[k])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = _curb_mat
	add_child(mmi)


const CANAL_LAMP_SPACING := 24.0
const CANAL_LAMP_K := 4   # embankment lamps at t = ±24 .. ±96 (alternating banks)
const CANAL_BED_SHADER := preload("res://shaders/canal_bed.gdshader")


func _canal_gap(t: float) -> bool:
	# Openings in the embankment: mid-lane bridge, boss-pit landings, base ends.
	return absf(t) < 14.0 or absf(t) > 118.0 or absf(absf(t) - 62.0) < 7.0


## A ribbon following the canal course: UV.x 0..1 bank to bank, UV.y metres along the centre.
func _canal_strip(width: float, y: float, mat: Material, step: float = 1.5) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	var t := -CANAL_END
	var along := CANAL_HALF - CANAL_END   # keeps the lamp streaks lined up with the quay lamps
	var prev_c := canal_point(t)
	var rows: Array = []
	while t <= CANAL_END + 0.01:
		var c := canal_point(t)
		along += c.distance_to(prev_c)
		prev_c = c
		var n := canal_normal(t) * width * 0.5
		rows.append([c - n, c + n, along])
		t += step
	for i in rows.size() - 1:
		var r0: Array = rows[i]
		var r1: Array = rows[i + 1]
		var v := [r0[0], r0[1], r1[1], r1[0]]
		var uv := [Vector2(0, r0[2]), Vector2(1, r0[2]), Vector2(1, r1[2]), Vector2(0, r1[2])]
		for idx in [0, 2, 1, 0, 3, 2]:
			st.set_uv(uv[idx])
			st.add_vertex(v[idx] + Vector3(0, y, 0))
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


## Box transform spanning a to b (local Z along a->b), with the given cross-section.
func _span_xf(a: Vector3, b: Vector3, w: float, h: float, extra: float = 0.0) -> Transform3D:
	var d := b - a
	var basis := Basis.looking_at(d.normalized(), Vector3.UP)
	return Transform3D(basis.scaled_local(Vector3(w, h, d.length() + extra)), (a + b) * 0.5)


func _canal() -> void:
	# A drained, shell-torn Victorian canal snaking between the bases: a mud and silt bed with a
	# sluggish oil trickle down the middle (shaders/water.gdshader), brick embankments with granite
	# coping and iron railings that are breached in places and spilled into the bed, and wrecked
	# narrowboats, a sunken boiler, blown lock gates and burst mains lying in the mud.
	# Walls stay visual only; the bed is walkable. Wrecks hug the walls and carry small
	# colliders, leaving the channel open.
	var m := ShaderMaterial.new()
	m.shader = CANAL_BED_SHADER
	m.set_shader_parameter("bed_width", 13.0)
	Tex.apply(m, "mud", "brown_mud_rocks_01")
	Tex.apply(m, "grit", "concrete_debris")
	_canal_strip(13.6, 0.025, m)
	# Dark oil down the channel. Visual only, so the bed stays walkable beside it.
	var oil := ShaderMaterial.new()
	oil.shader = WATER_SHADER
	oil.set_shader_parameter("canal_width", 6.2)
	var ribbon := _canal_strip(6.2, 0.09, oil)
	ribbon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Keep the shared map rng sequence identical to the old wall builder so the rest of the
	# procedural layout (ruins, camps, props) doesn't shift.
	var t := -135.0
	while t < 135.0:
		if not _canal_gap(t) and rng.randf() > 0.2:
			for _s in 2:
				rng.randf()
				rng.randf()
		t += 3.8
	var cr := RandomNumberGenerator.new()
	cr.seed = 90210
	var brick: Array[Transform3D] = []
	var stone: Array[Transform3D] = []
	var iron: Array[Transform3D] = []
	var posts: Array[Transform3D] = []
	var bollards: Array[Transform3D] = []
	var spill: Array[Transform3D] = []
	var seg_len := 3.0
	var n_seg := 0
	t = -135.0
	while t < 135.0:
		var t1 := minf(t + seg_len, CANAL_END)
		if t >= -CANAL_END and t1 > t and not _canal_gap(t) and not _canal_gap(t1):
			n_seg += 1
			for sgn in [-1.0, 1.0]:
				var o0: Vector3 = canal_normal(t) * sgn
				var o1: Vector3 = canal_normal(t1) * sgn
				var c0 := canal_point(t)
				var c1 := canal_point(t1)
				# Shell breaches: the wall is gone and its masonry has slumped into the bed.
				if cr.randf() < 0.1:
					var mid := (c0 + c1) * 0.5
					var on: Vector3 = (o0 + o1) * 0.5
					for k in cr.randi_range(7, 12):
						var sz := cr.randf_range(0.35, 1.1)
						var into := cr.randf_range(-1.2, 3.2)
						var p := mid + on * (6.8 - into) + (c1 - c0).normalized() * cr.randf_range(-1.6, 1.6)
						var b := Basis.from_euler(Vector3(cr.randf_range(-0.8, 0.8), cr.randf() * TAU, cr.randf_range(-0.8, 0.8)))
						spill.append(Transform3D(b.scaled_local(Vector3(sz * cr.randf_range(0.8, 1.6), sz * cr.randf_range(0.4, 0.8), sz)), p + Vector3(0, sz * 0.2, 0)))
					# A stump of wall left standing at one end.
					var stub := cr.randf_range(0.2, 0.5)
					brick.append(_span_xf(c0 + o0 * 6.85, c0.lerp(c1, 0.3) + on * 6.85, 0.55, stub).translated(Vector3(0, stub * 0.5, 0)))
					continue
				var wall_h := 0.62
				brick.append(_span_xf(c0 + o0 * 6.85, c1 + o1 * 6.85, 0.55, wall_h, 0.04).translated(Vector3(0, wall_h * 0.5, 0)))
				# Coping, sometimes cracked off and lying askew on the wall.
				var cop := _span_xf(c0 + o0 * 6.95, c1 + o1 * 6.95, 0.9, 0.14, 0.06).translated(Vector3(0, 0.69, 0))
				if cr.randf() < 0.08:
					cop = Transform3D(cop.basis.rotated(cop.basis.z.normalized(), cr.randf_range(-0.3, 0.3)), cop.origin + Vector3(0, 0.04, 0))
				stone.append(cop)
				# Iron railing on the land side: posts + top and mid rails; some runs blown away.
				if cr.randf() > 0.18:
					for k in 2:
						var tp := t + seg_len * (0.25 + 0.5 * k)
						posts.append(Transform3D(Basis(), canal_point(tp) + canal_normal(tp) * sgn * 7.25 + Vector3(0, 1.2, 0)))
					var bend := cr.randf_range(-0.12, 0.12) if cr.randf() < 0.25 else 0.0
					iron.append(_span_xf(c0 + o0 * 7.25, c1 + o1 * 7.25, 0.06, 0.06, 0.04).translated(Vector3(0, 1.66 + bend, 0)))
					iron.append(_span_xf(c0 + o0 * 7.25, c1 + o1 * 7.25, 0.04, 0.04, 0.04).translated(Vector3(0, 1.2, 0)))
				if n_seg % 5 == 1:
					bollards.append(Transform3D(Basis(), c0 + o0 * 6.68 + Vector3(0, 0.96, 0)))
		t += seg_len
	# Gap ends: granite piers capped with iron bollards; landing steps down into the boss pits.
	for g in [-14.0, 14.0, -55.0, 55.0, -69.0, 69.0, -118.0, 118.0]:
		for sgn in [-1.0, 1.0]:
			var p: Vector3 = canal_point(g) + canal_normal(g) * sgn * 6.95
			stone.append(Transform3D(Basis.looking_at(canal_tangent(g), Vector3.UP).scaled_local(Vector3(1.0, 1.3, 1.0)), p + Vector3(0, 0.65, 0)))
			bollards.append(Transform3D(Basis().scaled(Vector3(1.3, 0.6, 1.3)), p + Vector3(0, 1.42, 0)))
	for g in [-62.0, 62.0]:
		var gb := Basis.looking_at(canal_tangent(g), Vector3.UP)
		for sgn in [-1.0, 1.0]:
			for st in 3:
				var o: Vector3 = canal_normal(g) * sgn
				stone.append(Transform3D(gb.scaled_local(Vector3(0.75, 0.5 - st * 0.17, 9.0 - st * 1.2)), canal_point(g) + o * (6.6 - st * 0.7) + Vector3(0, (0.5 - st * 0.17) * 0.5, 0)))
	# Batch everything into a handful of MultiMeshes.
	var brick_mat := ShaderMaterial.new()
	brick_mat.shader = EMBANKMENT_SHADER
	brick_mat.set_shader_parameter("mode", 0)
	Tex.apply(brick_mat, "brk", "red_brick_03")
	var stone_mat := ShaderMaterial.new()
	stone_mat.shader = EMBANKMENT_SHADER
	stone_mat.set_shader_parameter("mode", 1)
	Tex.apply(stone_mat, "stn", "precast_stone_paving")
	var unit_box := BoxMesh.new()
	var post_mesh := CylinderMesh.new()
	post_mesh.top_radius = 0.045
	post_mesh.bottom_radius = 0.06
	post_mesh.height = 1.0
	post_mesh.radial_segments = 6
	post_mesh.rings = 1
	var bollard_mesh := CylinderMesh.new()
	bollard_mesh.top_radius = 0.26
	bollard_mesh.bottom_radius = 0.18
	bollard_mesh.height = 0.55
	bollard_mesh.radial_segments = 10
	bollard_mesh.rings = 1
	for batch in [[brick, unit_box, brick_mat], [stone, unit_box, stone_mat], [iron, unit_box, Steam.iron()], [posts, post_mesh, Steam.iron()], [bollards, bollard_mesh, Steam.iron()], [spill, chunk_mesh(7), _rubble_mat()]]:
		var xfs: Array[Transform3D] = batch[0]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = batch[1]
		mm.instance_count = xfs.size()
		for k in xfs.size():
			mm.set_instance_transform(k, xfs[k])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = batch[2]
		add_child(mmi)
	# Quay gas lamps on alternating banks.
	for k in range(-CANAL_LAMP_K, CANAL_LAMP_K + 1):
		if k == 0:
			continue
		var sgn := -1.0 if posmod(k, 2) == 0 else 1.0
		var tk := float(k) * CANAL_LAMP_SPACING
		var nrm := canal_normal(tk)
		var base := canal_point(tk) + nrm * sgn * 7.0
		Steam.cyl(self, 0.09, 3.1, base + Vector3(0, 0.76 + 1.55, 0), Steam.iron(), 8, 0.06)
		Steam.cyl(self, 0.2, 0.25, base + Vector3(0, 0.88, 0), Steam.iron(), 8)
		Steam.cyl(self, 0.24, 0.5, base + Vector3(0, 4.0, 0), Steam.brass(), 6, 0.14)
		Steam.sphere(self, 0.2, base + Vector3(0, 3.75, 0), Steam.glow(Color(1.0, 0.72, 0.35), 5.0))
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.68, 0.34)
		l.light_energy = 4.5
		l.omni_range = 12.0
		l.omni_attenuation = 1.1
		l.shadow_enabled = false
		l.position = base - nrm * sgn * 1.2 + Vector3(0, 3.4, 0)
		add_child(l)
		flicker_lights.append({"light": l, "base": 4.5, "phase": float(k) * 1.7, "amt": 0.05})
	_canal_wrecks()
	for end in [-1.0, 1.0]:
		_canal_outfall(end * CANAL_END, brick_mat, stone_mat)


## The channel ends in a brick headwall with an arched, barred culvert mouth, so the water runs
## into a tunnel instead of stopping at a cut edge.
func _canal_outfall(t: float, brick: Material, stone: Material) -> void:
	var root := Node3D.new()
	var inward := canal_tangent(t) * -signf(t)
	root.transform = Transform3D(Basis(Vector3.UP.cross(inward), Vector3.UP, inward), canal_point(t))
	add_child(root)
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.008, 0.006, 0.004)
	dark.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var iron := Steam.iron()
	# Headwall, coping and end piers.
	Steam.box(root, Vector3(14.4, 1.9, 1.6), Vector3(0, 0.95, -0.8), brick)
	Steam.box(root, Vector3(14.8, 0.28, 1.95), Vector3(0, 2.02, -0.8), stone)
	for x in [-7.2, 7.2]:
		Steam.box(root, Vector3(1.2, 2.6, 2.0), Vector3(x, 1.3, -0.8), stone)
		Steam.cyl(root, 0.4, 0.45, Vector3(x, 2.82, -0.8), iron, 10, 0.2)
	# Arched mouth: dark opening, stone voussoirs, iron bars.
	var mouth := Steam.cyl(root, 1.75, 0.1, Vector3(0, 0.08, 0.02), dark, 24)
	mouth.rotation.x = PI * 0.5
	for k in 11:
		var a := PI * float(k) / 10.0
		var v := Steam.box(root, Vector3(0.62, 0.46, 0.34), Vector3(cos(a) * 1.98, 0.08 + sin(a) * 1.62, 0.1), stone)
		v.rotation.z = a - PI * 0.5
	for k in range(-3, 4):
		var x := k * 0.45
		var h := sqrt(1.7 * 1.7 - x * x)
		Steam.box(root, Vector3(0.09, h, 0.09), Vector3(x, h * 0.5, 0.14), iron)
	Steam.box(root, Vector3(3.3, 0.09, 0.09), Vector3(0, 0.75, 0.15), iron)
	add_box_collider(root.transform * Vector3(0, 1.0, -0.8), Vector3(14.6, 2.0, 1.8), atan2(inward.x, inward.z))


## Wrecks in the canal bed. Each is placed on the blue half and mirrored onto the red half.
func _canal_wrecks() -> void:
	var root := Node3D.new()
	root.name = "CanalWrecks"
	static_root.add_child(root)
	var cr := RandomNumberGenerator.new()
	cr.seed = 4242
	# [t, side (+1/-1), kind]
	var spots := [[-30.0, 1.0, "boat"], [-96.0, -1.0, "boat"], [-44.0, -1.0, "boiler"], [-82.0, 1.0, "gate"], [-108.0, 1.0, "mains"], [-22.0, -1.0, "mains"], [-88.0, -1.0, "carriage"]]
	for sp in spots:
		for mirror_pass in 2:
			var tt: float = sp[0] * (1.0 if mirror_pass == 0 else -1.0)
			var sd: float = sp[1] * (1.0 if mirror_pass == 0 else -1.0)
			var tan := canal_tangent(tt)
			var nrm := canal_normal(tt) * sd
			var yaw := atan2(tan.x, tan.z)
			var c := canal_point(tt)
			match sp[2]:
				"boat":
					var p := c + nrm * 4.4
					_narrowboat(root, p, yaw, sd * 0.16, cr)
					add_box_collider(p + Vector3(0, 0.8, 0), Vector3(2.4, 1.6, 10.5), yaw)
				"boiler":
					var p := c + nrm * 4.6
					var bnode := Node3D.new()
					bnode.position = p
					bnode.rotation = Vector3(0, yaw + 0.25 * sd, 0)
					root.add_child(bnode)
					var shell := Steam.cyl(bnode, 1.25, 5.2, Vector3(0, 0.7, 0), Steam.metal(Color(0.14, 0.12, 0.1), 0.1, 0.85, 1.0, 0.6), 20)
					shell.rotation.x = PI * 0.5
					for k in 3:
						Steam.band(bnode, 1.29, Vector3(0, 0.7, -1.8 + k * 1.8), Steam.brass(), 0.12).rotation.x = PI * 0.5
					var cap := Steam.cyl(bnode, 1.3, 0.15, Vector3(0, 0.7, 2.62), Steam.iron(1.0), 20)
					cap.rotation.x = PI * 0.5
					Steam.cyl(bnode, 0.35, 1.4, Vector3(0.4, 1.9, 0.6), Steam.copper(), 10).rotation.z = 0.5
					Steam.gear(bnode, Vector3(-1.4, 0.35, -1.2), Vector3(0.3, 0, 1.2), 0.7, Steam.brass(), 12)
					add_box_collider(p + Vector3(0, 0.8, 0), Vector3(2.4, 1.6, 5.0), bnode.rotation.y)
				"gate":
					# A blown lock gate leaning out of the mud against the wall.
					var gnode := Node3D.new()
					gnode.position = c + nrm * 4.6
					gnode.rotation = Vector3(0.0, yaw + PI * 0.5, 0.0)
					root.add_child(gnode)
					var leaf := Node3D.new()
					leaf.rotation = Vector3(-0.55, 0, 0.12 * sd)
					gnode.add_child(leaf)
					for k in 5:
						Steam.box(leaf, Vector3(4.2, 0.36, 0.3), Vector3(0, 0.2 + k * 0.42, 0), Steam.wood())
					for xx in [-1.9, 0.0, 1.9]:
						Steam.box(leaf, Vector3(0.18, 2.3, 0.38), Vector3(xx, 1.05, 0.05), Steam.iron(1.0))
					Steam.box(leaf, Vector3(4.4, 0.16, 0.4), Vector3(0, 2.2, 0.05), Steam.iron(1.0))
					Steam.gear(gnode, Vector3(1.6, 0.25, 1.2), Vector3(0.2, 0, 1.3), 0.55, Steam.iron(), 10)
				"mains":
					# A burst steam main: two pipe lengths fallen across the bed, still venting.
					var a := c + nrm * 5.8 + Vector3(0, 0.35, 0)
					var b := c - nrm * 1.0 + tan * 3.5 + Vector3(0, 0.25, 0)
					Steam.pipe(root, a, b, 0.42, Steam.copper(), Steam.brass())
					Steam.pipe(root, a + tan * 1.3 + Vector3(0, -0.1, 0), a + tan * 1.3 - nrm * 3.0 + Vector3(0, -0.12, 0), 0.3, Steam.iron(), Steam.brass())
					Steam.steam(root, b + (b - a).normalized() * 0.45, 0.9, 0.45, (b - a).normalized() * 0.6)
				"carriage":
					var w := Vic.steam_carriage(root, c + nrm * 4.5 + Vector3(0, -0.35, 0), yaw + 0.6 * sd, true, cr)
					w.rotation.z = 0.35 * sd
					add_box_collider(c + nrm * 4.5 + Vector3(0, 0.8, 0), Vector3(2.4, 1.6, 3.4), yaw + 0.6 * sd)


## A wrecked canal narrowboat, nose down and listing in the mud.
func _narrowboat(parent: Node3D, pos: Vector3, yaw: float, roll: float, r: RandomNumberGenerator) -> Node3D:
	var root := Node3D.new()
	root.position = pos + Vector3(0, -0.25, 0)
	root.rotation = Vector3(r.randf_range(-0.05, 0.08), yaw, roll)
	parent.add_child(root)
	var hull := Steam.metal(Color(0.09, 0.08, 0.07), 0.05, 0.85, 1.0, 0.55)
	var paint := Steam.metal([Color(0.36, 0.08, 0.06), Color(0.08, 0.2, 0.13), Color(0.32, 0.24, 0.08)][r.randi() % 3], 0.0, 0.6, 0.0, 0.5)
	Steam.box(root, Vector3(2.1, 1.0, 9.0), Vector3(0, 0.5, 0), hull)
	# Bow and stern.
	var bow := Vic._prism(root, Vector3(2.1, 1.0, 1.6), Vector3(0, 0.5, 5.3), hull)
	bow.rotation = Vector3(PI * 0.5, 0, 0)
	bow.scale = Vector3(1, 1, 1)
	Steam.box(root, Vector3(1.9, 0.6, 1.2), Vector3(0, 0.45, -5.0), hull)
	# Painted gunwale strip and the cabin, roof partly caved in.
	Steam.box(root, Vector3(2.16, 0.18, 9.0), Vector3(0, 0.92, 0), paint)
	Steam.box(root, Vector3(1.7, 0.9, 5.0), Vector3(0, 1.45, -1.2), paint)
	var roof := Steam.box(root, Vector3(1.85, 0.08, 2.6), Vector3(0, 1.95, -2.4), Steam.iron())
	roof.rotation.z = 0.08
	var roof2 := Steam.box(root, Vector3(1.85, 0.08, 2.3), Vector3(0.25, 1.65, 0.2), Steam.iron())
	roof2.rotation = Vector3(0.35, 0, -0.45)
	for k in 4:
		Steam.box(root, Vector3(1.72, 0.28, 0.42), Vector3(0, 1.5, -3.2 + k * 1.1), Steam.metal(Color(0.03, 0.03, 0.035), 0.0, 0.2, 0.0, 0.2))
	# Stovepipe chimney (bent), tiller, coal heap in the hold.
	var ch := Steam.cyl(root, 0.11, 1.1, Vector3(0.4, 2.4, -3.0), Steam.iron(), 8)
	ch.rotation.z = 0.5
	Steam.box(root, Vector3(0.1, 0.1, 1.6), Vector3(0, 1.0, -5.9), Steam.iron())
	Steam.sphere(root, 0.95, Vector3(0, 1.0, 2.6), Steam.metal(Color(0.035, 0.033, 0.03), 0.0, 0.9, 0.0, 0.85), 0.45)
	Steam.cyl(root, 0.32, 0.6, Vector3(0.6, 1.2, 3.9), Steam.wood(), 10)
	return root


func _bases() -> void:
	for team in [D.TEAM_BLUE, D.TEAM_RED]:
		var f: Vector3 = fountains[team]
		var col: Color = D.TEAM_COLORS[team]
		# Dropship pad (the fountain / shop).
		var pad := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 7.5
		cyl.bottom_radius = 8.0
		cyl.height = 0.5
		cyl.radial_segments = 48
		pad.mesh = cyl
		var pm := StandardMaterial3D.new()
		pm.albedo_color = Color(0.16, 0.17, 0.19)
		pm.metallic = 0.6
		pm.roughness = 0.45
		pad.material_override = pm
		pad.position = f + Vector3(0, 0.25, 0)
		pad.set_meta("team", team)
		add_child(pad)
		var ring := MeshInstance3D.new()
		var tor := TorusMesh.new()
		tor.inner_radius = 6.6
		tor.outer_radius = 7.0
		tor.rings = 64
		ring.mesh = tor
		var rm := StandardMaterial3D.new()
		rm.albedo_color = col
		rm.emission_enabled = true
		rm.emission = col
		rm.emission_energy_multiplier = 3.0
		ring.material_override = rm
		ring.position = f + Vector3(0, 0.55, 0)
		ring.set_meta("team", team)
		add_child(ring)
		var light := OmniLight3D.new()
		light.light_color = col
		light.light_energy = 2.5
		light.omni_range = 18.0
		light.position = f + Vector3(0, 4, 0)
		light.set_meta("team", team)
		add_child(light)
		# Supply depot: shipping containers stacked around the pad.
		var dir_in := (Vector3.ZERO - f).normalized()
		var side := Vector3(-dir_in.z, 0, dir_in.x)
		for k in 5:
			var off := side * (k - 2) * 4.2 - dir_in * 10.0
			if k % 2 == 0:
				Vic.automaton(self, f + off, atan2(dir_in.x, dir_in.z), anim)
			else:
				for c2 in 3:
					Steam.box(self, Vector3(1.6, 1.6, 1.6), f + off + Vector3((c2 - 1) * 1.7, 0.8, 0), Steam.wood()).rotation.y = rng.randf_range(-0.1, 0.1)
				Steam.box(self, Vector3(1.6, 1.6, 1.6), f + off + Vector3(0.8, 2.4, 0), Steam.wood())
			add_box_collider(f + off + Vector3(0, 1.5, 0), Vector3(4.0, 3.0, 4.0), atan2(side.x, side.z))
		_blocked.append(Rect2(f.x - 30, f.z - 30, 60, 60))
		# Hardware bay: a roofless garage beside the pad where mechs are fitted with new gear.
		var garage = Garage.new()
		add_child(garage)
		var gs := -1.0 if team == D.TEAM_BLUE else 1.0
		garage.setup(self, team, f + Vector3(15.0 * gs, 0.0, 2.0 * gs), -PI * 0.5 * -gs)


# ---------------------------------------------------------------------------------------------
# Ruined blocks (the jungle) and the skyline beyond the playable area
# ---------------------------------------------------------------------------------------------

func _clear_of_play(p: Vector2, margin: float) -> bool:
	if dist_to_lanes(p) < D.ROAD_WIDTH * 0.5 + margin:
		return false
	if dist_to_canal(p) < 7.0 + margin:
		return false
	for team in [0, 1]:
		var bc: Vector3 = base_center(team)
		if p.distance_to(Vector2(bc.x, bc.z)) < WALL_R + 3.0 + margin:
			return false
	for c in camp_spots:
		var r := 15.0 if c.type == "boss" else 9.5
		if p.distance_to(Vector2(c.pos.x, c.pos.z)) < r + margin:
			return false
	for s in structure_spots:
		if p.distance_to(Vector2(s.pos.x, s.pos.z)) < 9.0 + margin:
			return false
	return true


func _ruins() -> void:
	# The jungle is everything that isn't a carved corridor. Mark walkable cells (lanes, streets,
	# canal, camp clearings, bases, alleys), then pack the rest solid with ruins and rubble mounds.
	_build_occupancy()
	gate_built = Gates.build_into(self)
	_landmarks()
	var cands: Array[Vector2i] = []
	for gy in GRID_N:
		for gx in GRID_N:
			if _occ[gy * GRID_N + gx] == 1:
				cands.append(Vector2i(gx, gy))
	for i in range(cands.size() - 1, 0, -1):
		var j := rng.randi() % (i + 1)
		var tmp := cands[i]
		cands[i] = cands[j]
		cands[j] = tmp
	for c in cands:
		if _occ[c.y * GRID_N + c.x] == 1:
			_try_ruin(_cell_center(c))
	# Leftover wall cells become rubble mounds so walls stay continuous.
	for gy in GRID_N:
		for gx in GRID_N:
			if _occ[gy * GRID_N + gx] == 1 and rng.randf() < 0.18:
				_rubble_mound(Vector2i(gx, gy))
	_flush_mounds()
	print("mounds: ", _mound_xfs.size())
	print("ruins placed: ", _placed.size(), " rejected ", _rej)


const GRID_CELL := 4.0
const GRID_N := 60          # covers [-120, 120]
var _occ := PackedByteArray()   # 0 = walkable, 1 = wall (free), 2 = wall (filled)
var alleys: Array = []

func _cell_center(c: Vector2i) -> Vector2:
	return Vector2((c.x + 0.5) * GRID_CELL - 120.0, (c.y + 0.5) * GRID_CELL - 120.0)


func _cell_of(p: Vector2) -> Vector2i:
	return Vector2i(int(floor((p.x + 120.0) / GRID_CELL)), int(floor((p.y + 120.0) / GRID_CELL)))


func _build_occupancy() -> void:
	# Alleys: each camp links to the nearest lane/street point and to its nearest neighbour camp.
	alleys.clear()
	for c in camp_spots:
		var cp := Vector2(c.pos.x, c.pos.z)
		var best := Vector2.ZERO
		var best_d := INF
		var segs: Array = []
		for lane in lanes.values():
			for i in lane.size() - 1:
				segs.append([Vector2(lane[i].x, lane[i].z), Vector2(lane[i + 1].x, lane[i + 1].z)])
		for st in streets:
			segs.append([Vector2(st[0].x, st[0].z), Vector2(st[1].x, st[1].z)])
		for sg in segs:
			var ab: Vector2 = sg[1] - sg[0]
			var t := clampf((cp - sg[0]).dot(ab) / ab.length_squared(), 0.0, 1.0)
			var q: Vector2 = sg[0] + ab * t
			if cp.distance_to(q) < best_d:
				best_d = cp.distance_to(q)
				best = q
		alleys.append([cp, best])
		var nb := Vector2.ZERO
		var nd := INF
		for o in camp_spots:
			var op := Vector2(o.pos.x, o.pos.z)
			var d := cp.distance_to(op)
			if d > 1.0 and d < nd:
				nd = d
				nb = op
		if nd < 48.0:
			alleys.append([cp, nb])
	_occ.resize(GRID_N * GRID_N)
	for gy in GRID_N:
		for gx in GRID_N:
			var p := _cell_center(Vector2i(gx, gy))
			var walk := false
			if absf(p.x) > D.MAP_HALF + 6.0 or absf(p.y) > D.MAP_HALF + 6.0:
				walk = true  # outside: skyline handles it
			elif dist_to_lanes(p) < D.ROAD_WIDTH * 0.5 + 4.0:
				walk = true
			elif dist_to_streets(p) < 5.5:
				walk = true
			elif dist_to_canal(p) < 9.0:
				walk = true
			else:
				for t in [0, 1]:
					var bc: Vector3 = base_center(t)
					if p.distance_to(Vector2(bc.x, bc.z)) < WALL_R + 1.0:
						walk = true
				for c in camp_spots:
					if p.distance_to(Vector2(c.pos.x, c.pos.z)) < (15.0 if c.type == "boss" else 9.0):
						walk = true
				for s in structure_spots:
					if p.distance_to(Vector2(s.pos.x, s.pos.z)) < 8.0:
						walk = true
				for a in alleys:
					if dist_to_segment(p, a[0], a[1]) < 4.0:
						walk = true
			_occ[gy * GRID_N + gx] = 0 if walk else 1


func _footprint_free(p: Vector2, hx: float, hz: float) -> bool:
	var c0 := _cell_of(p - Vector2(hx, hz))
	var c1 := _cell_of(p + Vector2(hx, hz))
	for gy in range(c0.y, c1.y + 1):
		for gx in range(c0.x, c1.x + 1):
			if gx < 0 or gy < 0 or gx >= GRID_N or gy >= GRID_N:
				return false
			if _occ[gy * GRID_N + gx] != 1:
				return false
	return true


func _mark(p: Vector2, hx: float, hz: float) -> void:
	var c0 := _cell_of(p - Vector2(hx, hz))
	var c1 := _cell_of(p + Vector2(hx, hz))
	for gy in range(maxi(c0.y, 0), mini(c1.y, GRID_N - 1) + 1):
		for gx in range(maxi(c0.x, 0), mini(c1.x, GRID_N - 1) + 1):
			_occ[gy * GRID_N + gx] = 2


var _mound_xfs: Array[Transform3D] = []

## A rubble heap: a low collapsed base plus tilted concrete slabs and chunks, so walls read as
## jagged debris instead of smooth blobs.
func _rubble_mound(c: Vector2i) -> void:
	var p := _cell_center(c)
	_occ[c.y * GRID_N + c.x] = 2
	var base_h := rng.randf_range(1.7, 3.6)
	_mound_xfs.append(Transform3D(Basis.from_euler(Vector3(rng.randf_range(-0.18, 0.18), rng.randf() * TAU, rng.randf_range(-0.18, 0.18))).scaled(Vector3(GRID_CELL * rng.randf_range(1.05, 1.55), base_h, GRID_CELL * rng.randf_range(1.05, 1.55))), Vector3(p.x, base_h * 0.38, p.y)))
	for k in rng.randi_range(8, 15):
		var w := rng.randf_range(0.7, 2.8)
		var d := rng.randf_range(0.55, 2.4)
		var t := rng.randf_range(0.4, 1.45)
		var basis := Basis.from_euler(Vector3(rng.randf_range(-1.25, 1.25), rng.randf() * TAU, rng.randf_range(-1.25, 1.25))).scaled(Vector3(w, t, d))
		var off := Vector3(rng.randf_range(-2.1, 2.1), base_h * rng.randf_range(0.45, 1.45) + rng.randf_range(0.0, 1.8), rng.randf_range(-2.1, 2.1))
		_mound_xfs.append(Transform3D(basis, Vector3(p.x, 0, p.y) + off))
	add_box_collider(Vector3(p.x, 2.1, p.y), Vector3(GRID_CELL * 1.15, 4.2, GRID_CELL * 1.15))
	_rubble_points.append({"pos": Vector3(p.x, 0, p.y), "r": GRID_CELL * 0.78})


func _flush_mounds() -> void:
	# Three chipped-chunk shapes instead of one clean box, so heaps read as broken masonry.
	const VARIANTS := 3
	var buckets: Array = []
	for v in VARIANTS:
		buckets.append([])
	for i in _mound_xfs.size():
		buckets[i % VARIANTS].append(_mound_xfs[i])
	for v in VARIANTS:
		var list: Array = buckets[v]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = chunk_mesh(v)
		mm.instance_count = list.size()
		for i in list.size():
			mm.set_instance_transform(i, list[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = _rubble_mat()
		static_root.add_child(mmi)


var _chunk_cache := {}

## A unit (1 m) masonry chunk: a subdivided box with chipped corners and edges, jittered faces and
## flat-shaded facets. Vertices that share a position move together so the shell stays closed.
func chunk_mesh(variant: int) -> ArrayMesh:
	if _chunk_cache.has(variant):
		return _chunk_cache[variant]
	var bm := BoxMesh.new()
	bm.subdivide_width = 2
	bm.subdivide_height = 1
	bm.subdivide_depth = 2
	var arr := bm.get_mesh_arrays()
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var r := RandomNumberGenerator.new()
	var moved := {}
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	for i in idx:
		var v: Vector3 = verts[i]
		var key := Vector3i(roundi(v.x * 100.0), roundi(v.y * 100.0), roundi(v.z * 100.0))
		if not moved.has(key):
			r.seed = hash(key) * 31 + variant * 7919 + 17
			var ext := Vector3(1.0 if absf(v.x) > 0.49 else 0.0, 1.0 if absf(v.y) > 0.49 else 0.0, 1.0 if absf(v.z) > 0.49 else 0.0)
			var e := ext.x + ext.y + ext.z
			var o := v
			if e >= 3.0:
				o -= v.sign() * ext * r.randf_range(0.1, 0.24)
			elif e >= 2.0:
				o -= v.sign() * ext * r.randf_range(0.02, 0.1)
			o += Vector3(r.randf_range(-0.07, 0.07), r.randf_range(-0.09, 0.09), r.randf_range(-0.07, 0.07))
			moved[key] = o
		st.add_vertex(moved[key])
	st.generate_normals()
	var mesh := st.commit()
	_chunk_cache[variant] = mesh
	return mesh


var _placed: Array = []   # [{p: Vector2, r: float}]
var _rej := {}
var _aabb_cache := {}

func _model_aabb(path: String) -> AABB:
	if _aabb_cache.has(path):
		return _aabb_cache[path]
	var n := load_model(path)
	var out := AABB()
	var first := true
	for mi in _meshes(n):
		var a := mi.get_aabb()
		out = a if first else out.merge(a)
		first = false
	n.free()
	_aabb_cache[path] = out
	return out


func dist_to_streets(p: Vector2) -> float:
	var best := INF
	for s in streets:
		best = minf(best, dist_to_segment(p, Vector2(s[0].x, s[0].z), Vector2(s[1].x, s[1].z)))
	return best


func _try_ruin(p: Vector2) -> void:
	var path: String
	var roll := rng.randf()
	if roll < 0.55:
		path = "res://assets/city/commercial/%s.glb" % COMMERCIAL[rng.randi() % COMMERCIAL.size()]
	else:
		path = "res://assets/city/industrial/%s.glb" % INDUSTRIAL[rng.randi() % INDUSTRIAL.size()]
	var aabb := _model_aabb(path)
	if aabb.size.y < 0.3:
		return
	# One storey, whole, so the camera looks over them. Tall shells sliced short just read as rubble.
	var sc := rng.randf_range(3.2, 4.6) / aabb.size.y
	var r := Vector2(aabb.size.x, aabb.size.z).length() * 0.5 * sc
	var yaw_i := rng.randi() % 4
	var hx := aabb.size.x * 0.5 * sc
	var hz := aabb.size.z * 0.5 * sc
	if yaw_i % 2 == 1:
		var t := hx
		hx = hz
		hz = t
	if not _footprint_free(p, hx * 0.8, hz * 0.8):
		_rej["occ"] = _rej.get("occ", 0) + 1
		return
	_mark(p, hx * 0.8, hz * 0.8)
	_placed.append({"p": p, "r": r})
	var yaw := yaw_i * PI * 0.5 + rng.randf_range(-0.03, 0.03)
	var cut := 1000.0
	var res := place_ruin(path, Vector3(p.x, 0, p.y), yaw, sc, rng.randf_range(0.02, 0.16), rng.randf_range(0.05, 0.2), cut)
	var node: Node3D = res[0]
	var size: Vector3 = aabb.size * sc
	var center := node.transform * aabb.get_center()
	add_box_collider(Vector3(center.x, 2.5, center.z), Vector3(size.x * 0.95, 5.0, size.z * 0.95), yaw)
	if cut < 900.0:
		# Collapsed floors piled up inside the shell.
		var fill := MeshInstance3D.new()
		var bm := BoxMesh.new()
		var fh := clampf(cut * rng.randf_range(0.3, 0.6), 1.2, size.y * 0.8)
		bm.size = Vector3(size.x * 0.9, fh, size.z * 0.9)
		bm.subdivide_width = 6
		bm.subdivide_depth = 6
		fill.mesh = bm
		fill.material_override = _rubble_mat()
		fill.position = Vector3(center.x, fh * 0.5, center.z)
		fill.rotation = Vector3(rng.randf_range(-0.05, 0.05), yaw, rng.randf_range(-0.05, 0.05))
		static_root.add_child(fill)
	_rubble_points.append({"pos": Vector3(p.x, 0, p.y), "r": maxf(size.x, size.z) * 0.6})
	if rng.randf() < 0.35:
		var glow := OmniLight3D.new()
		glow.light_color = Color(1.0, 0.62, 0.28)
		glow.light_energy = 2.2
		glow.omni_range = 6.5
		glow.shadow_enabled = false
		glow.position = Vector3(p.x, 2.4, p.y)
		add_child(glow)


func _skyline() -> void:
	# Victorian city beyond the walls: rowhouse terraces, Gothic spires, clock towers and factory
	# smokestacks belching coal smoke. Grand quarters behind each base, slums elsewhere.
	var x := -176.0
	var towers := 0
	while x <= 176.0:
		var z := -176.0
		while z <= 176.0:
			var m := maxf(absf(x), absf(z))
			if m > 108.0:
				var p := Vector3(x + rng.randf_range(-2, 2), 0, z + rng.randf_range(-2, 2))
				# The camera sits behind each fountain. Tall shells there hide the pad, so the
				# spawn corners stay one storey and the spires stay out on the open rim.
				var by_spawn := false
				for t in [0, 1]:
					var bc: Vector3 = base_center(t)
					if Vector2(p.x, p.z).distance_to(Vector2(bc.x, bc.z)) < WALL_R + 26.0:
						by_spawn = true
				var grand := district(Vector2(p.x, p.z) * 0.72)
				var far := m > 140.0 and not by_spawn
				var roll := rng.randf()
				var yaw := (rng.randi() % 4) * PI * 0.5
				if by_spawn:
					pass
				elif roll < 0.06:
					Vic.gothic_spire(self, p, rng.randf_range(18.0, 32.0) * (1.35 if far else 1.0), rng)
				elif roll < 0.1 and grand < 0.5:
					Vic.smokestack(self, p, rng.randf_range(20.0, 32.0), 1.4)
				elif roll < 0.12 and towers < 6:
					towers += 1
					Vic.clock_tower(self, p, rng.randf_range(14.0, 20.0), anim, grand)
				else:
					var h := rng.randf_range(10.0, 18.0) * (1.5 if far else 1.05)
					Vic.rowhouse(self, p, yaw, rng.randf_range(10.0, 14.0), rng.randf_range(8.0, 12.0), h, grand, rng)
			z += 14.0
		x += 14.0


## Landmarks inside the play area, mirrored for both halves so neither side gets better cover.
func _landmarks() -> void:
	var cands: Array[Vector2] = []
	for gy in GRID_N:
		for gx in GRID_N:
			if _occ[gy * GRID_N + gx] == 1:
				cands.append(_cell_center(Vector2i(gx, gy)))
	var plan := [
		{"kind": "factory", "hx": 7.0, "hz": 5.0, "near": [82.0, 160.0], "n": 2},
		{"kind": "clock", "hx": 4.0, "hz": 4.0, "near": [84.0, 120.0], "n": 1},
		{"kind": "loco", "hx": 3.0, "hz": 9.0, "near": [82.0, 150.0], "n": 1},
		{"kind": "row", "hx": 6.0, "hz": 5.0, "near": [78.0, 115.0], "n": 4},
	]
	var bc: Vector3 = base_center(D.TEAM_BLUE)
	var bcp := Vector2(bc.x, bc.z)
	var count := 0
	for item in plan:
		var placed := 0
		for i in range(cands.size() - 1, 0, -1):
			var j := rng.randi() % (i + 1)
			var tmp := cands[i]
			cands[i] = cands[j]
			cands[j] = tmp
		for p in cands:
			if placed >= item.n:
				break
			var d := p.distance_to(bcp)
			if d < item.near[0] or d > item.near[1]:
				continue
			var m3 := mirror(Vector3(p.x, 0, p.y))
			var q := Vector2(m3.x, m3.z)
			if p.distance_to(q) < 30.0:
				continue
			if not _footprint_free(p, item.hx, item.hz) or not _footprint_free(q, item.hx, item.hz):
				continue
			_mark(p, item.hx, item.hz)
			_mark(q, item.hx, item.hz)
			print("  landmark ", item.kind, " at ", p.round(), " / ", q.round())
			for pt in [p, q]:
				_build_landmark(item.kind, pt, item.hx, item.hz)
				_placed.append({"p": pt, "r": maxf(item.hx, item.hz)})
			placed += 1
			count += 2
	print("landmarks: ", count)


func _build_landmark(kind: String, p: Vector2, hx: float, hz: float) -> void:
	var pos := Vector3(p.x, 0, p.y)
	var grand := district(p)
	match kind:
		"clock":
			Vic.clock_tower(static_root, pos, 9.0, anim, 1.0)
			add_box_collider(pos + Vector3(0, 2.5, 0), Vector3(hx * 2.0, 5.0, hz * 2.0))
		"factory":
			Vic.factory(static_root, pos, 0.0, hx * 2.0 - 1.0, hz * 2.0 - 1.0, anim, rng)
			add_box_collider(pos + Vector3(0, 2.5, 0), Vector3(hx * 2.0, 5.0, hz * 2.0))
		"loco":
			Vic.locomotive(static_root, pos + Vector3(0, 0.3, 0), rng.randf_range(-0.2, 0.2), rng.randf_range(0.15, 0.3))
			add_box_collider(pos + Vector3(0, 2.0, 0), Vector3(hx * 2.0, 4.0, hz * 2.0), 0.0)
		"row":
			Vic.rowhouse(static_root, pos, (rng.randi() % 2) * PI * 0.5 * 0.0, hx * 2.0 - 1.0, hz * 2.0 - 1.0, rng.randf_range(7.0, 10.0), grand, rng)
			add_box_collider(pos + Vector3(0, 2.5, 0), Vector3(hx * 2.0, 5.0, hz * 2.0))


# ---------------------------------------------------------------------------------------------
# Wrecks, props, rubble, craters
# ---------------------------------------------------------------------------------------------

var _rubble_points: Array = []
var _fire_spots: Array = []

func _wrecks_and_props() -> void:
	for lane_name in lanes:
		var pts: Array = lanes[lane_name]
		for s in pts.size() - 2:
			var a: Vector3 = pts[s]
			var b: Vector3 = pts[s + 1]
			var dir := (b - a).normalized()
			var side := Vector3(-dir.z, 0, dir.x)
			var length := a.distance_to(b)
			var t := 6.0
			while t < length - 6.0:
				var base := a + dir * t
				var sgn := -1.0 if rng.randf() < 0.5 else 1.0
				var roll := rng.randf()
				if roll < 0.32:
					# Burnt car pushed onto the shoulder, sometimes on its roof.
					var off := side * sgn * (D.ROAD_WIDTH * 0.5 + rng.randf_range(0.5, 3.0))
					Vic.steam_carriage(static_root, base + off, rng.randf() * TAU, true, rng)
				elif roll < 0.48:
					var off2 := side * sgn * (D.ROAD_WIDTH * 0.5 + 1.2)
					for k in rng.randi_range(2, 4):
						var cp: Vector3 = base + off2 + dir * rng.randf_range(-1.5, 1.5) + side * rng.randf_range(-0.5, 0.5)
						if rng.randf() < 0.5:
							Steam.cyl(static_root, 0.45, 1.2, cp + Vector3(0, 0.6, 0), Steam.wood(), 10)
							Steam.band(static_root, 0.47, cp + Vector3(0, 0.3, 0), Steam.iron(), 0.08)
							Steam.band(static_root, 0.47, cp + Vector3(0, 0.9, 0), Steam.iron(), 0.08)
						else:
							Steam.box(static_root, Vector3(1.1, 1.1, 1.1), cp + Vector3(0, 0.55, 0), Steam.wood()).rotation.y = rng.randf() * TAU
				elif roll < 0.62:
					var prop: String = STREET_PROPS[rng.randi() % STREET_PROPS.size()]
					var off := side * sgn * (D.ROAD_WIDTH * 0.5 + 1.4)
					var r := place_ruin("res://assets/city/roads/%s.glb" % prop, base + off, atan2(dir.x, dir.z) + (PI if sgn > 0 else 0.0), 5.0, 0.7, 0.5, 1000.0)
					if rng.randf() < 0.45:
						r[0].rotation.x = rng.randf_range(-0.6, 0.6)  # bent / toppled
				elif roll < 0.8:
					# Broken cobbles and crates stay on the kerb, never in the carriageway.
					var off := side * sgn * (D.ROAD_WIDTH * 0.5 + rng.randf_range(0.8, 2.4)) + dir * rng.randf_range(-1.5, 1.5)
					var deb := place_ruin("res://assets/cars/%s.glb" % DEBRIS[rng.randi() % DEBRIS.size()], base + off, rng.randf() * TAU, 2.0, 0.8, 0.8, 1000.0, 0.7)
					deb[0].rotation.x = rng.randf_range(-0.4, 0.4)
				t += rng.randf_range(7.0, 13.0)
	# Wrecks scattered through the jungle streets too.
	for i in 40:
		var p := Vector2(rng.randf_range(-100, 100), rng.randf_range(-100, 100))
		if _clear_of_play(p, 1.0) and _free_spot(p, 4.0):
			Vic.steam_carriage(static_root, Vector3(p.x, 0, p.y), rng.randf() * TAU, true, rng)


## Fallen mechs, 2–3× a living hero, in pieces so they never read as camps or players.
## Blue-half only — _symmetrize clones them onto red.
func _dead_mechs() -> void:
	var n := 0
	var tries := 0
	var used: Array[Vector2] = []
	while n < 6 and tries < 500:
		tries += 1
		var p := Vector2(rng.randf_range(-100.0, 100.0), rng.randf_range(-100.0, 100.0))
		if p.y - p.x <= 4.0:
			continue
		var dl := dist_to_lanes(p)
		if dl < 9.0 or dl > 16.0:
			continue
		if dist_to_canal(p) < 8.0:
			continue
		var c := _cell_of(p)
		if c.x < 0 or c.y < 0 or c.x >= GRID_N or c.y >= GRID_N:
			continue
		# Walkable cells only — rubble mounds (occ==2) bury the wreck.
		if _occ[c.y * GRID_N + c.x] != 0:
			continue
		var close := false
		for u in used:
			if p.distance_to(u) < 22.0:
				close = true
				break
		if close:
			continue
		used.append(p)
		_one_dead_mech(Vector3(p.x, 0, p.y), n)
		n += 1
	print("dead mechs: ", n)


func _one_dead_mech(pos: Vector3, variant: int) -> void:
	var root := Node3D.new()
	root.name = "DeadMech_%d" % variant
	root.position = pos
	root.rotation = Vector3(rng.randf_range(-0.18, 0.28), rng.randf() * TAU, rng.randf_range(-0.45, 0.45))
	static_root.add_child(root)
	var rust: Material = Steam.metal(Color(0.28, 0.14, 0.08), 0.2, 0.9, 0.55, 0.72)
	var soot: Material = Steam.iron(1.0)
	var brass_dead: Material = Steam.metal(Color(0.48, 0.34, 0.16), 0.45, 0.75, 0.25, 0.58)
	# Torso on its side — much bigger than a living platform.
	Steam.box(root, Vector3(4.2, 2.6, 2.9), Vector3(0, 1.35, 0), rust)
	Steam.box(root, Vector3(2.6, 0.45, 3.1), Vector3(0, 2.75, 0.1), soot)
	Steam.cyl(root, 0.55, 1.6, Vector3(0, 2.1, 1.4), soot, 10)
	# Head torn off and sitting in the dirt.
	Steam.sphere(root, 0.95, Vector3(2.8, 0.75, 1.7), rust)
	Steam.cyl(root, 0.38, 0.55, Vector3(2.8, 1.25, 1.7), soot, 8)
	Steam.sphere(root, 0.14, Vector3(3.0, 0.9, 2.4), Steam.glow(Color(0.28, 0.04, 0.02), 0.35))
	# Ripped arm + gun housing on the ground.
	var arm: Node3D = Steam.cyl(root, 0.36, 3.1, Vector3(-2.8, 0.55, 0.3), soot, 8)
	arm.rotation = Vector3(1.15, 0.35, 0.75)
	Steam.box(root, Vector3(1.05, 0.8, 1.9), Vector3(-3.6, 0.4, 2.0), brass_dead)
	for k in 3:
		Steam.cyl(root, 0.08, 1.4, Vector3(-3.6 + float(k) * 0.22, 0.55, 2.7), soot, 6).rotation.x = PI * 0.5
	# Legs blown off, scattered.
	var leg_a: Node3D = Steam.cyl(root, 0.42, 2.5, Vector3(0.7, 0.45, -2.6), rust, 8)
	leg_a.rotation = Vector3(1.35, 0.25, 0.4)
	var leg_b: Node3D = Steam.cyl(root, 0.4, 2.1, Vector3(-1.0, 0.35, -2.9), rust, 8)
	leg_b.rotation = Vector3(0.95, -0.55, 1.05)
	Steam.box(root, Vector3(1.05, 0.38, 1.55), Vector3(-1.0, 0.22, -3.8), soot)
	Steam.gear(root, Vector3(1.35, 0.45, 0.7), Vector3(0.9, 0.2, 0.35), 0.85, brass_dead, 10)
	Steam.gear(root, Vector3(-1.5, 0.3, 1.1), Vector3(1.2, 0.4, 0.1), 0.55, soot, 8)
	if variant % 2 == 1:
		Steam.box(root, Vector3(1.8, 0.7, 1.2), Vector3(1.6, 0.4, -1.4), rust).rotation = Vector3(0.4, 0.6, 0.3)
		Steam.cyl(root, 0.7, 1.8, Vector3(-0.4, 0.7, 2.2), soot, 12).rotation.x = 1.1
	add_box_collider(pos + Vector3(0, 1.5, 0), Vector3(6.2, 3.0, 6.2), root.rotation.y)


var _rubble_shader_mat: ShaderMaterial

func _rubble_mat() -> ShaderMaterial:
	if _rubble_shader_mat == null:
		_rubble_shader_mat = ShaderMaterial.new()
		_rubble_shader_mat.shader = RUBBLE_SHADER
		Tex.apply(_rubble_shader_mat, "rub", "rubble")
		Tex.apply(_rubble_shader_mat, "brk", "broken_brick_wall")
		_rubble_shader_mat.set_shader_parameter("dust_alb", Tex.tex("concrete_debris_diff"))
	return _rubble_shader_mat


func _free_spot(p: Vector2, r: float) -> bool:
	if dist_to_streets(p) < 3.5:
		return true
	for o in _placed:
		if p.distance_to(o.p) < o.r + r:
			return false
	return true


func _rubble() -> void:
	var rock := SphereMesh.new()
	rock.radial_segments = 6
	rock.rings = 3
	rock.radius = 0.5
	rock.height = 0.7
	var slab := BoxMesh.new()
	slab.size = Vector3(1.0, 0.35, 0.8)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.4, 0.38, 0.35)
	mat.roughness = 1.0
	mat.vertex_color_use_as_albedo = true
	# Loose chunks use the same chipped masonry shapes and textured rubble material as the heaps.
	rock = null
	slab = null
	for mesh in [chunk_mesh(4), chunk_mesh(5)]:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = mesh
		var xfs: Array[Transform3D] = []
		var cols: Array[Color] = []
		for rp in _rubble_points:
			var n := rng.randi_range(8, 18)
			for k in n:
				var ang := rng.randf() * TAU
				var d: float = rp.r * rng.randf_range(0.7, 1.25)
				var p: Vector3 = rp.pos + Vector3(cos(ang) * d, 0, sin(ang) * d)
				if dist_to_lanes(Vector2(p.x, p.z)) < D.ROAD_WIDTH * 0.5:
					continue
				var s := rng.randf_range(0.6, 2.2)
				var basis := Basis.from_euler(Vector3(rng.randf_range(-0.5, 0.5), rng.randf() * TAU, rng.randf_range(-0.5, 0.5))).scaled(Vector3(s * rng.randf_range(0.7, 1.5), s * rng.randf_range(0.5, 1.0), s))
				xfs.append(Transform3D(basis, p + Vector3(0, s * 0.12, 0)))
				var g := rng.randf_range(0.65, 1.05)
				cols.append(Color(g, g * 0.97, g * 0.92))
		mm.instance_count = xfs.size()
		for k in xfs.size():
			mm.set_instance_transform(k, xfs[k])
			mm.set_instance_color(k, cols[k])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = _rubble_mat()
		add_child(mmi)


func _crater_texture() -> ImageTexture:
	var size := 256
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var noise := FastNoiseLite.new()
	noise.seed = 7
	noise.frequency = 0.03
	for y in size:
		for x in size:
			var uv := Vector2(x, y) / size * 2.0 - Vector2.ONE
			var r := uv.length()
			var n := noise.get_noise_2d(x, y) * 0.5 + 0.5
			var rr := r + (n - 0.5) * 0.35
			var a := clampf(1.0 - smoothstep(0.55, 1.0, rr), 0.0, 1.0)
			var core := 1.0 - smoothstep(0.0, 0.45, rr)
			var c := Color(0.03, 0.028, 0.025).lerp(Color(0.12, 0.1, 0.085), smoothstep(0.2, 0.9, rr))
			c = c.lerp(Color(0.015, 0.012, 0.01), core * 0.7)
			c.a = a * (0.85 + n * 0.15)
			img.set_pixel(x, y, c)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _craters() -> void:
	var tex := _crater_texture()
	for i in 70:
		var p := Vector3(rng.randf_range(-105, 105), 0, rng.randf_range(-105, 105))
		var dec := Decal.new()
		var s := rng.randf_range(4.0, 11.0)
		dec.size = Vector3(s, 4.0, s)
		dec.texture_albedo = tex
		dec.albedo_mix = 1.0
		dec.upper_fade = 0.2
		dec.lower_fade = 0.2
		dec.position = p
		dec.rotation.y = rng.randf() * TAU
		add_child(dec)


# ---------------------------------------------------------------------------------------------
# Fires and smoke
# ---------------------------------------------------------------------------------------------

func _particle_mesh(shader: Shader, size: float) -> QuadMesh:
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	var m := ShaderMaterial.new()
	m.shader = shader
	q.material = m
	return q


func make_fire(pos: Vector3, strength: float = 1.0, with_light: bool = true) -> Node3D:
	var root := Node3D.new()
	root.position = pos
	add_child(root)
	# Flames
	var fire := GPUParticles3D.new()
	fire.amount = int(40 * strength)
	fire.lifetime = 0.9
	fire.draw_pass_1 = _particle_mesh(FIRE_SHADER, 1.6 * strength)
	var fp := ParticleProcessMaterial.new()
	fp.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	fp.emission_sphere_radius = 1.2 * strength
	fp.direction = Vector3.UP
	fp.spread = 12.0
	fp.initial_velocity_min = 2.0
	fp.initial_velocity_max = 4.0
	fp.gravity = Vector3(0, 1.5, 0)
	fp.scale_min = 0.7
	fp.scale_max = 1.4
	var fc := Gradient.new()
	fc.set_color(0, Color(1.0, 0.85, 0.4, 0.9))
	fc.add_point(0.35, Color(1.0, 0.45, 0.1, 0.8))
	fc.set_color(fc.get_point_count() - 1, Color(0.4, 0.08, 0.02, 0.0))
	var fct := GradientTexture1D.new()
	fct.gradient = fc
	fp.color_ramp = fct
	var sc := Curve.new()
	sc.add_point(Vector2(0, 0.6))
	sc.add_point(Vector2(0.5, 1.0))
	sc.add_point(Vector2(1, 0.2))
	var sct := CurveTexture.new()
	sct.curve = sc
	fp.scale_curve = sct
	fire.process_material = fp
	fire.visibility_aabb = AABB(Vector3(-6, -2, -6), Vector3(12, 14, 12))
	root.add_child(fire)
	# Smoke column
	var smoke := GPUParticles3D.new()
	smoke.amount = int(36 * strength)
	smoke.lifetime = 9.0
	smoke.draw_pass_1 = _particle_mesh(SMOKE_SHADER, 4.5 * strength)
	var sp := ParticleProcessMaterial.new()
	sp.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	sp.emission_sphere_radius = 1.0
	sp.direction = Vector3(0.25, 1, 0.1)
	sp.spread = 8.0
	sp.initial_velocity_min = 2.0
	sp.initial_velocity_max = 3.2
	sp.gravity = Vector3(0.35, 0.2, 0.12)
	sp.damping_min = 0.1
	sp.damping_max = 0.2
	sp.scale_min = 0.8
	sp.scale_max = 1.3
	var ssc := Curve.new()
	ssc.add_point(Vector2(0, 0.4))
	ssc.add_point(Vector2(1, 3.2))
	var ssct := CurveTexture.new()
	ssct.curve = ssc
	sp.scale_curve = ssct
	var sg := Gradient.new()
	sg.set_color(0, Color(0.12, 0.1, 0.09, 0.0))
	sg.add_point(0.08, Color(0.12, 0.1, 0.09, 0.45))
	sg.add_point(0.6, Color(0.2, 0.19, 0.18, 0.22))
	sg.set_color(sg.get_point_count() - 1, Color(0.28, 0.27, 0.26, 0.0))
	var sgt := GradientTexture1D.new()
	sgt.gradient = sg
	sp.color_ramp = sgt
	smoke.process_material = sp
	smoke.position = Vector3(0, 1.5, 0)
	smoke.visibility_aabb = AABB(Vector3(-20, -2, -20), Vector3(50, 60, 50))
	smoke.preprocess = 9.0
	root.add_child(smoke)
	# Embers
	var embers := GPUParticles3D.new()
	embers.amount = 16
	embers.lifetime = 2.5
	embers.draw_pass_1 = _particle_mesh(FIRE_SHADER, 0.22)
	var ep := ParticleProcessMaterial.new()
	ep.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	ep.emission_sphere_radius = 1.5
	ep.direction = Vector3.UP
	ep.spread = 35.0
	ep.initial_velocity_min = 3.0
	ep.initial_velocity_max = 6.0
	ep.gravity = Vector3(0.6, 0.6, 0.2)
	ep.turbulence_enabled = true
	ep.turbulence_noise_strength = 2.0
	ep.color = Color(1.0, 0.55, 0.15, 1.0)
	embers.process_material = ep
	embers.visibility_aabb = AABB(Vector3(-10, -2, -10), Vector3(20, 25, 20))
	root.add_child(embers)
	if with_light:
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.5, 0.18)
		l.light_energy = 2.4 * strength
		l.omni_range = 14.0 * strength
		l.omni_attenuation = 1.4
		l.position = Vector3(0, 2.0, 0)
		l.shadow_enabled = false
		root.add_child(l)
		fire_lights.append(l)
	return root


func _fires() -> void:
	var lit := 0
	for p in _fire_spots:
		make_fire(p, rng.randf_range(0.8, 1.4), lit < 14)
		lit += 1
	# Burning wrecks along the lanes.
	for lane_name in lanes:
		var pts: Array = lanes[lane_name]
		for k in 2:
			var s := rng.randi() % (pts.size() - 2)
			var p: Vector3 = pts[s].lerp(pts[s + 1], rng.randf_range(0.2, 0.8))
			var dir: Vector3 = (pts[s + 1] - pts[s]).normalized()
			var side := Vector3(-dir.z, 0, dir.x)
			p += side * (D.ROAD_WIDTH * 0.5 + 2.0) * (-1.0 if rng.randf() < 0.5 else 1.0)
			make_fire(p + Vector3(0, 0.5, 0), 0.7, true)


func _process(delta: float) -> void:
	var ft := Time.get_ticks_msec() / 1000.0
	for f in flicker_lights:
		if f.light == null or not is_instance_valid(f.light):
			continue
		var w: float = sin(ft * 9.0 + f.phase) * 0.5 + sin(ft * 23.0 + f.phase * 2.0) * 0.3 + sin(ft * 3.1 + f.phase) * 0.2
		(f.light as OmniLight3D).light_energy = f.base * (1.0 + w * f.amt)
	for an in anim:
		if an.node == null or not is_instance_valid(an.node):
			continue
		var nd: Node3D = an.node
		match an.kind:
			"spin_z":
				nd.rotation.z += an.speed * delta
			"spin_zl":
				nd.rotate_object_local(Vector3.FORWARD, an.speed * delta)
			_:
				nd.rotate_object_local(Vector3.UP, an.speed * delta)
	for a in airships:
		a.a += a.speed * delta
		var n: Node3D = a.node
		n.position = Vector3(cos(a.a) * a.r, a.y + sin(a.a * 3.0) * 1.2, sin(a.a) * a.r)
		n.rotation.y = atan2(-sin(a.a) * sign(a.speed), cos(a.a) * sign(a.speed))
		var pr := n.get_node_or_null("Prop")
		if pr:
			pr.rotate_object_local(Vector3.UP, delta * 9.0)
	var t := Time.get_ticks_msec() / 1000.0
	# Structure-damage fires are freed when a reactor respawns: drop their lights.
	if fire_lights.any(func(x): return not is_instance_valid(x)):
		fire_lights = fire_lights.filter(func(x): return is_instance_valid(x))
	for i in fire_lights.size():
		var l: OmniLight3D = fire_lights[i]
		l.light_energy = 2.0 + sin(t * 9.0 + i * 1.7) * 0.35 + sin(t * 23.0 + i) * 0.25


# ---------------------------------------------------------------------------------------------
# Bounds + navigation
# ---------------------------------------------------------------------------------------------

# ---------------------------------------------------------------------------------------------
# Steampunk dressing: gas lamps, steam vents, copper pipelines, airships
# ---------------------------------------------------------------------------------------------

var airships: Array = []

func _steamworks() -> void:
	_bridges()
	_gas_lamps()
	_jungle_lights()
	_pipelines()
	_vents()
	_airships()


func _gas_lamps() -> void:
	var post_mm := MultiMesh.new()
	post_mm.transform_format = MultiMesh.TRANSFORM_3D
	var post := CylinderMesh.new()
	post.top_radius = 0.12
	post.bottom_radius = 0.2
	post.height = 5.2
	post.radial_segments = 8
	post_mm.mesh = post
	var cage_mm := MultiMesh.new()
	cage_mm.transform_format = MultiMesh.TRANSFORM_3D
	var cage := CylinderMesh.new()
	cage.top_radius = 0.22
	cage.bottom_radius = 0.42
	cage.height = 0.8
	cage.radial_segments = 6
	cage_mm.mesh = cage
	var glass_mm := MultiMesh.new()
	glass_mm.transform_format = MultiMesh.TRANSFORM_3D
	var glass := SphereMesh.new()
	glass.radius = 0.3
	glass.height = 0.6
	glass.radial_segments = 8
	glass.rings = 4
	glass_mm.mesh = glass
	var posts: Array[Transform3D] = []
	var lamps: Array[Vector3] = []
	for lane_name in lanes:
		var pts: Array = lanes[lane_name]
		for sgi in pts.size() - 2:
			var a: Vector3 = pts[sgi]
			var b: Vector3 = pts[sgi + 1]
			var dir := (b - a).normalized()
			var side := Vector3(-dir.z, 0, dir.x)
			var length := a.distance_to(b)
			var t := 10.0
			var flip := 1.0
			while t < length - 6.0:
				var base: Vector3 = a + dir * t + side * flip * (D.ROAD_WIDTH * 0.5 + 0.9)
				var tilt := Vector3(rng.randf_range(-0.12, 0.12), 0, rng.randf_range(-0.12, 0.12)) if rng.randf() < 0.3 else Vector3.ZERO
				var basis := Basis.from_euler(tilt)
				posts.append(Transform3D(basis, base + basis * Vector3(0, 2.6, 0)))
				lamps.append(base + basis * Vector3(0, 5.4, 0))
				flip = -flip
				t += 24.0
	post_mm.instance_count = posts.size()
	cage_mm.instance_count = lamps.size()
	glass_mm.instance_count = lamps.size()
	for i in posts.size():
		post_mm.set_instance_transform(i, posts[i])
		cage_mm.set_instance_transform(i, Transform3D(Basis(), lamps[i] + Vector3(0, 0.35, 0)))
		glass_mm.set_instance_transform(i, Transform3D(Basis(), lamps[i]))
	for pair in [[post_mm, Steam.iron()], [cage_mm, Steam.brass()], [glass_mm, Steam.glow(Color(1.0, 0.72, 0.35), 5.0)]]:
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = pair[0]
		mmi.material_override = pair[1]
		add_child(mmi)
	# Every lamp throws a warm pool of light onto the road at dusk (no shadows, short range).
	for i in lamps.size():
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.66, 0.3)
		l.light_energy = 9.0
		l.omni_range = 19.0
		l.omni_attenuation = 0.9
		l.light_volumetric_fog_energy = 1.6
		l.position = lamps[i] - Vector3(0, 0.3, 0)
		add_child(l)
		flicker_lights.append({"light": l, "base": 9.0, "phase": rng.randf() * TAU, "amt": 0.06})


func _bridges() -> void:
	# Iron bridges wherever a lane crosses the canal.
	for lane_name in lanes:
		var pts: Array = lanes[lane_name]
		for sgi in pts.size() - 1:
			var a: Vector3 = pts[sgi]
			var b: Vector3 = pts[sgi + 1]
			var n := int(a.distance_to(b) / 0.5)
			var start := -1
			for k in n + 1:
				var p: Vector3 = a.lerp(b, float(k) / n)
				var wet := dist_to_canal(Vector2(p.x, p.z)) < 6.5
				if wet and start < 0:
					start = k
				elif not wet and start >= 0:
					Vic.iron_bridge(self, a.lerp(b, float(start - 2) / n), a.lerp(b, float(k + 2) / n), D.ROAD_WIDTH)
					start = -1


func _jungle_lights() -> void:
	# Scattered light sources through the ruins so the jungle isn't pitch black at dusk:
	# hanging lanterns, oil braziers, glowing furnace grates and lit windows of half-dead buildings.
	var placed: Array[Vector2] = []
	var tries := 0
	var kinds := ["lantern", "lantern", "brazier", "furnace", "window"]
	while placed.size() < 90 and tries < 5000:
		tries += 1
		var p := Vector2(rng.randf_range(-112, 112), rng.randf_range(-112, 112))
		if dist_to_lanes(p) < D.ROAD_WIDTH * 0.5 + 6.0 or dist_to_canal(p) < 6.0:
			continue
		var inside := false
		for r in _blocked:
			if (r as Rect2).grow(-0.5).has_point(p):
				inside = true
				break
		if inside:
			continue
		var close := false
		for q in placed:
			if q.distance_to(p) < 11.0:
				close = true
				break
		if close:
			continue
		placed.append(p)
		_jungle_light(Vector3(p.x, 0, p.y), kinds[rng.randi() % kinds.size()])
	# Every camp gets a pair of lanterns so fights there read clearly.
	for c in camp_spots:
		for k in 2:
			var a := rng.randf() * TAU
			var r := 7.0 if c.type != "boss" else 12.0
			_jungle_light(c.pos + Vector3(cos(a) * r, 0, sin(a) * r), "lantern")
	print("jungle lights: ", placed.size())


func _jungle_light(pos: Vector3, kind: String) -> void:
	var root := Node3D.new()
	root.position = pos
	root.rotation.y = rng.randf() * TAU
	add_child(root)
	var col := Color(1.0, 0.62, 0.28)
	var energy := 7.0
	var rng_r := 17.0
	var h := 2.5
	match kind:
		"lantern":
			Steam.cyl(root, 0.1, 3.6, Vector3(0, 1.8, 0), Steam.iron(), 6)
			Steam.box(root, Vector3(1.0, 0.1, 0.1), Vector3(0.45, 3.5, 0), Steam.iron())
			Steam.cyl(root, 0.18, 0.45, Vector3(0.85, 3.1, 0), Steam.brass(), 6, 0.12)
			Steam.sphere(root, 0.24, Vector3(0.85, 3.0, 0), Steam.glow(col, 6.0))
			h = 3.0
		"brazier":
			Steam.cyl(root, 0.5, 0.9, Vector3(0, 0.45, 0), Steam.iron(1.0), 10, 0.6)
			Steam.cyl(root, 0.52, 0.08, Vector3(0, 0.92, 0), Steam.glow(Color(1.0, 0.45, 0.12), 4.0), 10)
			col = Color(1.0, 0.5, 0.18)
			energy = 8.0
			h = 1.6
		"furnace":
			Steam.box(root, Vector3(1.6, 1.4, 1.2), Vector3(0, 0.7, 0), Steam.iron(1.0))
			Steam.box(root, Vector3(0.9, 0.5, 0.05), Vector3(0, 0.6, 0.62), Steam.glow(Color(1.0, 0.4, 0.1), 4.0))
			Steam.chimney(root, Vector3(0.3, 1.4, -0.2), 2.2, 0.18, 0.5)
			col = Color(1.0, 0.42, 0.14)
			energy = 7.0
			h = 1.0
		"window":
			# A lone lit window/doorway frame among the rubble.
			Steam.box(root, Vector3(2.2, 3.0, 0.4), Vector3(0, 1.5, 0), Steam.iron())
			Steam.box(root, Vector3(1.1, 1.6, 0.05), Vector3(0, 1.7, 0.22), Steam.glow(Color(1.0, 0.75, 0.4), 2.5))
			col = Color(1.0, 0.72, 0.4)
			energy = 5.5
			h = 1.8
	var l := OmniLight3D.new()
	l.light_color = col
	l.light_energy = energy
	l.omni_range = rng_r
	l.omni_attenuation = 0.95
	l.light_volumetric_fog_energy = 1.5
	l.position = Vector3(0.85 if kind == "lantern" else 0.0, h, 0.6 if kind in ["furnace", "window"] else 0.0)
	root.add_child(l)
	flicker_lights.append({"light": l, "base": energy, "phase": rng.randf() * TAU, "amt": 0.25 if kind in ["brazier", "furnace"] else 0.07})


func _pipelines() -> void:
	# Copper steam mains along one shoulder of every lane, on iron trestles, with valve wheels
	# and the odd ruptured section venting steam.
	var pipe_root := Node3D.new()
	pipe_root.name = "Pipes"
	static_root.add_child(pipe_root)
	var cu := Steam.copper()
	var br := Steam.brass()
	var ir := Steam.iron()
	for lane_name in lanes:
		var pts: Array = lanes[lane_name]
		for sgi in pts.size() - 2:
			var a: Vector3 = pts[sgi]
			var b: Vector3 = pts[sgi + 1]
			var dir := (b - a).normalized()
			var side := Vector3(-dir.z, 0, dir.x)
			var length := a.distance_to(b)
			var sgn := 1.0 if (sgi + lane_name.length()) % 2 == 0 else -1.0
			var off := side * sgn * (D.ROAD_WIDTH * 0.5 + 2.0)
			var t := 14.0
			while t < length - 14.0:
				var run := rng.randf_range(14.0, 26.0)
				var t2 := minf(t + run, length - 12.0)
				var p0 := a + dir * t + off + Vector3(0, 1.3, 0)
				var p1 := a + dir * t2 + off + Vector3(0, 1.3, 0)
				# Skip anything that would cross a structure or camp clearing.
				var blocked := false
				var q0 := Vector2(p0.x, p0.z)
				var q1 := Vector2(p1.x, p1.z)
				for st in structure_spots:
					if dist_to_segment(Vector2(st.pos.x, st.pos.z), q0, q1) < 7.0:
						blocked = true
				# Keep alley mouths and side streets open.
				for seg in alleys + streets:
					var s0 := Vector2(seg[0].x, seg[0].y) if seg[0] is Vector2 else Vector2(seg[0].x, seg[0].z)
					var s1 := Vector2(seg[1].x, seg[1].y) if seg[1] is Vector2 else Vector2(seg[1].x, seg[1].z)
					for k2 in 9:
						var sp := s0.lerp(s1, k2 / 8.0)
						if dist_to_segment(sp, q0, q1) < 6.0:
							blocked = true
				if dist_to_canal(q0) < 12.0 or dist_to_canal(q1) < 12.0 or dist_to_canal((q0 + q1) * 0.5) < 12.0:
					blocked = true
				# Never run through a base wall gate.
				for tm in [0, 1]:
					var bc: Vector3 = base_center(tm)
					var c2 := Vector2(bc.x, bc.z)
					var r0 := q0.distance_to(c2)
					var r1 := q1.distance_to(c2)
					if minf(r0, r1) < WALL_R + 6.0 and maxf(r0, r1) > WALL_R - 6.0:
						blocked = true
				if not blocked:
					Steam.pipe(pipe_root, p0, p1, 0.42, cu, br)
					Steam.pipe(pipe_root, p0 + side * sgn * 1.0 + Vector3(0, -0.45, 0), p1 + side * sgn * 1.0 + Vector3(0, -0.45, 0), 0.28, ir, br)
					var k := 0.0
					while k <= t2 - t:
						var q := a + dir * (t + k) + off
						Steam.box(pipe_root, Vector3(0.25, 1.3, 2.2), q + side * sgn * 0.5 + Vector3(0, 0.65, 0), ir).global_basis = Basis.looking_at(side, Vector3.UP)
						k += 5.0
					if rng.randf() < 0.5:
						var vw := Steam.gear(pipe_root, (p0 + p1) * 0.5 + Vector3(0, 0.75, 0), Vector3.ZERO, 0.45, br, 6)
						vw.name = "Valve"
					if rng.randf() < 0.35:
						Steam.steam(pipe_root, p1 + dir * 0.4, 0.7, 0.3, dir * 0.8)
					add_box_collider((p0 + p1) * 0.5 + side * sgn * 0.5 - Vector3(0, 0.3, 0), Vector3(2.4, 2.0, p0.distance_to(p1)), atan2(dir.x, dir.z))
				t = t2 + rng.randf_range(8.0, 16.0)


func _vents() -> void:
	# Street grates belching steam up through the asphalt.
	var grate_mat := Steam.iron()
	for lane_name in lanes:
		var pts: Array = lanes[lane_name]
		for k in 4:
			var sgi := rng.randi() % (pts.size() - 2)
			var a: Vector3 = pts[sgi]
			var b: Vector3 = pts[sgi + 1]
			var dir := (b - a).normalized()
			var side := Vector3(-dir.z, 0, dir.x)
			var p := a.lerp(b, rng.randf_range(0.15, 0.85)) + side * rng.randf_range(-3.5, 3.5)
			var g := Steam.box(self, Vector3(1.6, 0.08, 1.0), p + Vector3(0, 0.06, 0), grate_mat)
			g.rotation.y = atan2(dir.x, dir.z)
			for bar in 4:
				Steam.box(g, Vector3(1.5, 0.06, 0.08), Vector3(0, 0.05, -0.36 + bar * 0.24), Steam.brass())
			Steam.steam(self, p + Vector3(0, 0.2, 0), 1.2, 0.5)
	for c in camp_spots:
		if rng.randf() < 0.6:
			Steam.steam(self, c.pos + Vector3(rng.randf_range(-5, 5), 0.2, rng.randf_range(-5, 5)), 1.0, 0.6)


func _airships() -> void:
	# Dirigibles drifting around the edge of the city, visible at the screen margins.
	for i in 5:
		var ship := Node3D.new()
		ship.set_meta("nosym", true)
		add_child(ship)
		var envelope := Steam.sphere(ship, 3.0, Vector3.ZERO, Steam.metal(Color(0.42, 0.36, 0.3), 0.0, 0.5, 0.0, 0.75))
		envelope.scale = Vector3(1.0, 1.0, 3.6)
		for z in [-6.0, -2.0, 2.0, 6.0]:
			Steam.band(ship, 3.0 * sqrt(maxf(0.0, 1.0 - pow(z / 10.8, 2.0))), Vector3(0, 0, z), Steam.brass(), 0.2).rotation.x = PI * 0.5
		Steam.box(ship, Vector3(1.6, 1.0, 5.0), Vector3(0, -3.6, 0), Steam.brass(1.0))
		Steam.box(ship, Vector3(0.2, 3.0, 2.2), Vector3(0, 0.8, -10.0), Steam.copper())
		Steam.box(ship, Vector3(3.0, 0.2, 2.0), Vector3(0, 0, -9.8), Steam.copper())
		var prop := Steam.gear(ship, Vector3(0, -3.4, -3.2), Vector3(PI * 0.5, 0, 0), 1.0, Steam.iron(), 4)
		prop.name = "Prop"
		Steam.chimney(ship, Vector3(0, -3.2, 1.6), 1.2, 0.18, 0.6)
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.7, 0.35)
		l.light_energy = 2.0
		l.omni_range = 6.0
		l.position = Vector3(0, -4.2, 0)
		ship.add_child(l)
		for mi in ship.find_children("*", "MeshInstance3D", true, false):
			(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if i < 2:
			var gl := Vic.glider(self)
			gl.set_meta("nosym", true)
			airships.append({"node": gl, "r": rng.randf_range(90.0, 125.0), "a": rng.randf() * TAU, "speed": 0.05 * (1.0 if i == 0 else -1.0), "y": rng.randf_range(20.0, 26.0), "glider": true})
		airships.append({"node": ship, "r": rng.randf_range(135.0, 165.0), "a": rng.randf() * TAU, "speed": rng.randf_range(0.012, 0.022) * (1.0 if i % 2 == 0 else -1.0), "y": rng.randf_range(26.0, 40.0)})


## Solid footprints for towers, reactors and cores, baked into the navmesh so every unit paths
## around them instead of walking through.
const FOOTPRINTS := {"outer": 4.2, "inner": 4.4, "base": 4.4, "nexus_t": 4.4, "inhib": 5.0, "nexus": 9.5}

func _structure_footprints() -> void:
	for s in structure_spots:
		var w: float = FOOTPRINTS[s.kind]
		add_box_collider(s.pos + Vector3(0, 2.0, 0), Vector3(w, 4.0, w))


func _bounds() -> void:
	var h := D.MAP_HALF + 2.0
	add_box_collider(Vector3(0, 2, -h), Vector3(2 * h + 4, 4, 2))
	add_box_collider(Vector3(0, 2, h), Vector3(2 * h + 4, 4, 2))
	add_box_collider(Vector3(-h, 2, 0), Vector3(2, 4, 2 * h + 4))
	add_box_collider(Vector3(h, 2, 0), Vector3(2, 4, 2 * h + 4))


func _bake_nav() -> void:
	var nm := NavigationMesh.new()
	nm.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nm.geometry_collision_mask = 1
	nm.cell_size = 0.5
	nm.cell_height = 0.25
	nm.agent_radius = 1.0
	nm.agent_height = 3.0
	nm.agent_max_climb = 0.6
	nm.region_min_size = 4.0
	# Offset a quarter cell so the voxel grid is symmetric under the map's 180° rotation while wall
	# edges (laid on whole metres) fall mid-cell: no rounding ties, so both halves bake identically.
	nm.filter_baking_aabb = AABB(Vector3(-114.25, -2, -114.25), Vector3(228.5, 10, 228.5))
	nav_region.navigation_mesh = nm
	NavigationServer3D.map_set_cell_size(get_world_3d().navigation_map, 0.5)
	NavigationServer3D.map_set_cell_height(get_world_3d().navigation_map, 0.25)
	nav_region.bake_navigation_mesh(false)
