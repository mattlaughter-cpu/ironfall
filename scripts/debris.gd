extends RefCounted
## Battlefield clutter: heaps of loose bricks, broken masonry and steampunk scrap (gears, burst
## pipes, girders, riveted plates, barrels, half-buried cog wheels) scattered along the roads,
## side streets, camp clearings and the feet of the ruins. Visual only (no colliders, so pathing
## is unchanged), batched into a few MultiMeshes, and kept off the lane centres, structures,
## base plazas, camp centres and the canal bed.

const Steam = preload("res://scripts/steam.gd")
const Tex = preload("res://scripts/tex.gd")
const D = preload("res://scripts/data.gd")
const BRICK_SHADER := preload("res://shaders/brick.gdshader")

const BRICK_COLS := [Color(0.42, 0.17, 0.11), Color(0.47, 0.21, 0.13), Color(0.36, 0.15, 0.11), Color(0.28, 0.15, 0.12), Color(0.5, 0.4, 0.27), Color(0.2, 0.11, 0.09)]

static var _r: RandomNumberGenerator
static var _map
static var _b: Dictionary


static func build(map) -> int:
	_r = RandomNumberGenerator.new()
	_r.seed = 7331
	_map = map
	_b = {}
	for k in ["brick", "chunk", "gear_b", "gear_i", "pipe_c", "pipe_i", "plate", "girder", "barrel"]:
		_b[k] = []
	_b["brick_col"] = []
	var n := 0
	# Roadsides: both shoulders of every lane, every few metres.
	var half: float = D.ROAD_WIDTH * 0.5
	for lane in map.lanes.values():
		for i in lane.size() - 1:
			n += _along(map, lane[i], lane[i + 1], half, 0.2, 4.5, 4.5, 8.5, 0.8)
	# Side streets.
	for st in map.streets:
		n += _along(map, st[0], st[1], 4.0, 0.0, 3.0, 5.0, 9.0, 0.65)
	# Alleys between camps and roads.
	for a in map.alleys:
		var a0: Vector2 = a[0]
		var a1: Vector2 = a[1]
		n += _along(map, Vector3(a0.x, 0, a0.y), Vector3(a1.x, 0, a1.y), 3.0, 0.0, 2.0, 6.0, 10.0, 0.55)
	# Camp clearings: a ring of junk round each.
	for c in map.camp_spots:
		var cp := Vector2(c.pos.x, c.pos.z)
		var rad := 13.0 if c.type == "boss" else 7.5
		for k in _r.randi_range(4, 7):
			var ang := _r.randf() * TAU
			var p := cp + Vector2(cos(ang), sin(ang)) * _r.randf_range(rad - 1.5, rad + 2.5)
			if _ok(map, p):
				_cluster(map, p)
				n += 1
	# Feet of the ruins and rubble heaps.
	var pts: Array = map._rubble_points.duplicate()
	for i in range(pts.size() - 1, 0, -1):
		var j := _r.randi() % (i + 1)
		var tmp = pts[i]
		pts[i] = pts[j]
		pts[j] = tmp
	var used := 0
	for rp in pts:
		if used >= 220:
			break
		var ang := _r.randf() * TAU
		var p: Vector2 = Vector2(rp.pos.x, rp.pos.z) + Vector2(cos(ang), sin(ang)) * rp.r * _r.randf_range(0.9, 1.5)
		if _ok(map, p):
			_cluster(map, p)
			used += 1
			n += 1
	# Random fill anywhere open.
	for k in 400:
		var p := Vector2(_r.randf_range(-112, 112), _r.randf_range(-112, 112))
		if _ok(map, p) and map.dist_to_lanes(p) > half + 1.0:
			_cluster(map, p)
			n += 1
	_flush(map)
	return n


## Clusters along a road segment, on both sides, starting `off_min..off_max` beyond `half`.
static func _along(map, a: Vector3, b: Vector3, half_w: float, off_min: float, off_max: float, step_min: float, step_max: float, prob: float) -> int:
	var n := 0
	var a2 := Vector2(a.x, a.z)
	var b2 := Vector2(b.x, b.z)
	var d := (b2 - a2)
	var length := d.length()
	if length < 1.0:
		return 0
	d /= length
	var side := Vector2(-d.y, d.x)
	var t := _r.randf_range(0.0, step_max)
	while t < length:
		for sgn in [-1.0, 1.0]:
			if _r.randf() < prob:
				var p: Vector2 = a2 + d * t + side * sgn * (half_w + _r.randf_range(off_min, off_max))
				if _ok(map, p):
					_cluster(map, p)
					n += 1
		t += _r.randf_range(step_min, step_max)
	return n


static func _ok(map, p: Vector2) -> bool:
	if absf(p.x) > D.MAP_HALF - 2.0 or absf(p.y) > D.MAP_HALF - 2.0:
		return false
	if map.dist_to_lanes(p) < D.ROAD_WIDTH * 0.5 - 0.6:
		return false
	if map.dist_to_canal(p) < 7.8:
		return false
	for t in [0, 1]:
		var bc: Vector3 = map.base_center(t)
		if p.distance_to(Vector2(bc.x, bc.z)) < map.WALL_R + 2.0:
			return false
	for s in map.structure_spots:
		if p.distance_to(Vector2(s.pos.x, s.pos.z)) < 7.5:
			return false
	for c in map.camp_spots:
		if p.distance_to(Vector2(c.pos.x, c.pos.z)) < (9.0 if c.type == "boss" else 4.5):
			return false
	return true


static func _cluster(map, p: Vector2) -> void:
	var roll := _r.randf()
	if roll < 0.42:
		_bricks(p, _r.randf_range(0.7, 1.8), _r.randi_range(14, 42))
		_chunks(p, _r.randi_range(1, 4), 0.25, 0.7, 1.4)
	elif roll < 0.62:
		_chunks(p, _r.randi_range(4, 9), 0.4, 1.3, 2.0)
		_bricks(p, _r.randf_range(1.0, 2.0), _r.randi_range(8, 18))
	else:
		_scrap(p)
		if _r.randf() < 0.5:
			_bricks(p + Vector2(_r.randf_range(-1.5, 1.5), _r.randf_range(-1.5, 1.5)), 0.8, _r.randi_range(6, 14))


static func _bricks(c: Vector2, radius: float, count: int) -> void:
	for k in count:
		var ang := _r.randf() * TAU
		var dn := sqrt(_r.randf())
		var d := dn * radius
		var p := c + Vector2(cos(ang), sin(ang)) * d
		var heap := (1.0 - dn * dn) * radius * 0.32 * _r.randf()
		var basis := Basis.from_euler(Vector3(_r.randf_range(-0.35, 0.35) + (0.0 if _r.randf() < 0.8 else PI * 0.5), _r.randf() * TAU, _r.randf_range(-0.35, 0.35)))
		if _on_road(p):
			continue
		var sz := Vector3(0.56, 0.18, 0.27) * _r.randf_range(0.9, 1.1)
		if _r.randf() < 0.22:
			sz.x *= _r.randf_range(0.4, 0.65)  # half bats
		_b.brick.append(Transform3D(basis.scaled_local(sz), Vector3(p.x, 0.04 + heap, p.y)))
		var col: Color = BRICK_COLS[_r.randi() % BRICK_COLS.size()]
		var v := _r.randf_range(0.85, 1.15)
		_b.brick_col.append(Color(col.r * v, col.g * v, col.b * v, _r.randf()))


static func _on_road(p: Vector2) -> bool:
	return _map.dist_to_lanes(p) < D.ROAD_WIDTH * 0.5 - 0.4 or _map.dist_to_canal(p) < 7.4


static func _chunks(c: Vector2, count: int, smin: float, smax: float, spread: float) -> void:
	for k in count:
		var p := c + Vector2(_r.randf_range(-spread, spread), _r.randf_range(-spread, spread))
		if _on_road(p):
			continue
		var s := _r.randf_range(smin, smax)
		var basis := Basis.from_euler(Vector3(_r.randf_range(-0.6, 0.6), _r.randf() * TAU, _r.randf_range(-0.6, 0.6))).scaled_local(Vector3(s * _r.randf_range(0.8, 1.6), s * _r.randf_range(0.35, 0.8), s))
		_b.chunk.append(Transform3D(basis, Vector3(p.x, s * 0.15, p.y)))


static func _scrap(c: Vector2) -> void:
	# Gears lying in the dirt (brass or iron), some half-buried upright.
	for k in _r.randi_range(1, 3):
		var p := c + Vector2(_r.randf_range(-1.6, 1.6), _r.randf_range(-1.6, 1.6))
		if _on_road(p):
			continue
		var rad := _r.randf_range(0.28, 0.85)
		var basis: Basis
		var y: float
		if _r.randf() < 0.18:
			rad = _r.randf_range(0.9, 1.5)
			basis = Basis.from_euler(Vector3(PI * 0.5 + _r.randf_range(-0.25, 0.25), _r.randf() * TAU, 0))
			y = rad * _r.randf_range(0.25, 0.55)
		else:
			basis = Basis.from_euler(Vector3(_r.randf_range(-0.3, 0.3), _r.randf() * TAU, _r.randf_range(-0.3, 0.3)))
			y = rad * 0.08
		var xf := Transform3D(basis.scaled_local(Vector3.ONE * rad), Vector3(p.x, y, p.y))
		(_b.gear_b if _r.randf() < 0.45 else _b.gear_i).append(xf)
	# Burst pipe lengths.
	for k in _r.randi_range(0, 2):
		var p := c + Vector2(_r.randf_range(-1.8, 1.8), _r.randf_range(-1.8, 1.8))
		if _on_road(p):
			continue
		var rad := _r.randf_range(0.1, 0.3)
		var length := _r.randf_range(1.4, 3.6)
		var basis := Basis.from_euler(Vector3(PI * 0.5 + _r.randf_range(-0.12, 0.12), _r.randf() * TAU, 0)).scaled_local(Vector3(rad, length, rad))
		var xf := Transform3D(basis, Vector3(p.x, rad * 0.9, p.y))
		(_b.pipe_c if _r.randf() < 0.5 else _b.pipe_i).append(xf)
	# Riveted plates torn off boilers and hulls.
	for k in _r.randi_range(0, 2):
		var p := c + Vector2(_r.randf_range(-1.8, 1.8), _r.randf_range(-1.8, 1.8))
		if _on_road(p):
			continue
		var basis := Basis.from_euler(Vector3(_r.randf_range(-0.45, 0.45), _r.randf() * TAU, _r.randf_range(-0.45, 0.45))).scaled_local(Vector3(_r.randf_range(0.8, 1.8), 0.05, _r.randf_range(0.6, 1.3)))
		_b.plate.append(Transform3D(basis, Vector3(p.x, 0.2, p.y)))
	# A fallen girder.
	var gp := c + Vector2(_r.randf_range(-1.0, 1.0), _r.randf_range(-1.0, 1.0))
	if _r.randf() < 0.35 and not _on_road(gp):
		var p := gp
		var length := _r.randf_range(2.5, 6.0)
		var s := _r.randf_range(0.8, 1.3)
		var basis := Basis.from_euler(Vector3(_r.randf_range(-0.18, 0.18), _r.randf() * TAU, _r.randf_range(-0.5, 0.5))).scaled_local(Vector3(s, s, length))
		_b.girder.append(Transform3D(basis, Vector3(p.x, 0.22 * s, p.y)))
	# A barrel, upright or rolled over.
	var bp := c + Vector2(_r.randf_range(-1.6, 1.6), _r.randf_range(-1.6, 1.6))
	if _r.randf() < 0.35 and not _on_road(bp):
		var p := bp
		var basis: Basis
		var y := 0.55
		if _r.randf() < 0.5:
			basis = Basis.from_euler(Vector3(PI * 0.5, _r.randf() * TAU, 0))
			y = 0.4
		else:
			basis = Basis.from_euler(Vector3(_r.randf_range(-0.08, 0.08), _r.randf() * TAU, 0))
		_b.barrel.append(Transform3D(basis, Vector3(p.x, y, p.y)))


static func _brick_mesh() -> ArrayMesh:
	# A unit box with knocked corners; flat-shaded.
	var bm := BoxMesh.new()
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
			r.seed = hash(key) + 99
			moved[key] = v - v.sign() * Vector3(r.randf_range(0.0, 0.08), r.randf_range(0.0, 0.12), r.randf_range(0.0, 0.1))
		st.add_vertex(moved[key])
	st.generate_normals()
	return st.commit()


static func _girder_mesh() -> ArrayMesh:
	# I-beam, 1 m long along Z, ~0.3 m deep.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for part in [[Vector3(0.3, 0.035, 1.0), Vector3(0, 0.15, 0)], [Vector3(0.3, 0.035, 1.0), Vector3(0, -0.15, 0)], [Vector3(0.035, 0.3, 1.0), Vector3.ZERO]]:
		var b := BoxMesh.new()
		b.size = part[0]
		st.append_from(b, 0, Transform3D(Basis(), part[1]))
	st.generate_normals()
	return st.commit()


static func _flush(map) -> void:
	var brick_mat := ShaderMaterial.new()
	brick_mat.shader = BRICK_SHADER
	brick_mat.set_shader_parameter("grain_alb", Tex.tex("concrete_debris_diff"))
	brick_mat.set_shader_parameter("grain_nor", Tex.tex("rubble_nor"))
	var pipe := CylinderMesh.new()
	pipe.top_radius = 1.0
	pipe.bottom_radius = 1.0
	pipe.height = 1.0
	pipe.radial_segments = 10
	pipe.rings = 1
	var barrel := CylinderMesh.new()
	barrel.top_radius = 0.38
	barrel.bottom_radius = 0.38
	barrel.height = 1.05
	barrel.radial_segments = 12
	barrel.rings = 1
	var plate := BoxMesh.new()
	var gear := Steam.gear_mesh(1.0, 0.2, 12)
	var batches := [
		["brick", _brick_mesh(), brick_mat, false],
		["chunk", map.chunk_mesh(10), map._rubble_mat(), true],
		["gear_b", gear, Steam.brass(), true],
		["gear_i", gear, Steam.iron(), true],
		["pipe_c", pipe, Steam.copper(), true],
		["pipe_i", pipe, Steam.iron(), true],
		["plate", plate, Steam.iron(1.0), true],
		["girder", _girder_mesh(), Steam.metal(Color(0.2, 0.12, 0.08), 0.0, 0.85, 1.0, 0.7), true],
		["barrel", barrel, Steam.wood(), true],
	]
	for bt in batches:
		var xfs: Array = _b[bt[0]]
		if xfs.is_empty():
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = bt[0] == "brick"
		mm.mesh = bt[1]
		mm.instance_count = xfs.size()
		for k in xfs.size():
			mm.set_instance_transform(k, xfs[k])
			if mm.use_colors:
				mm.set_instance_color(k, _b.brick_col[k])
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "Debris_" + bt[0]
		mmi.multimesh = mm
		mmi.material_override = bt[2]
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if bt[3] else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		map.add_child(mmi)
		print("debris %s: %d" % [bt[0], xfs.size()])
