extends Node3D
## Hardware bay at each team's fountain: a roofless brick garage with an open front, a parts rack,
## a workbench, steam and an overhead crane. Two mechs stand on hydraulic lifts while robotic
## arms weld new hardware onto them (the same assemble-and-snap morph as the purchase popup), so
## the shop reads as a place. Built before the nav bake (walls are colliders); the live parts are
## not merged, they animate in _process.

const D = preload("res://scripts/data.gd")
const Steam = preload("res://scripts/steam.gd")
const Vic = preload("res://scripts/victorian.gd")
const Parts = preload("res://scripts/platform_parts.gd")
const Hardware = preload("res://scripts/hardware.gd")
const MECH_SHADER := preload("res://shaders/mech_steam.gdshader")

const L := 18.0            # length along local x
const W := 8.4             # depth along local z; the open front faces local -z
const HL := 9.0
const HW := 4.2
const WALL_H := 2.8
const BAY_Z := -0.5
const ARM_L1 := 1.9
const ARM_L2 := 1.9
const FAMILIES := ["plating", "melee", "ballistic", "energy", "servo", "mobility", "core", "mend"]
const BAYS := [
	{"x": -4.6, "model": "Stan", "frame": "assault", "scale": 0.86},
	{"x": 4.6, "model": "Leela", "frame": "skirmish", "scale": 0.98},
]

var map
var team := 0
var yaw := 0.0
var rng := RandomNumberGenerator.new()
var _t := 0.0
var _ids: Array = []
var _bays: Array = []
var _arms: Array = []
var _gears: Array = []
var _crane: Dictionary = {}
var _tc := Color.WHITE


func setup(map_node, team_id: int, center: Vector3, yaw_rad: float) -> void:
	map = map_node
	team = team_id
	yaw = yaw_rad
	_tc = D.TEAM_COLORS[team]
	position = center
	rotation.y = yaw
	set_meta("team", team)
	name = "Garage%d" % team
	rng.seed = 7100 + team * 31
	for k in D.ITEMS:
		if str(D.ITEMS[k].family) in FAMILIES:
			_ids.append(k)
	_build_static()
	_build_live()


## Local garage point -> world (this node sits under the map at the origin).
func _w(p: Vector3) -> Vector3:
	return position + Basis(Vector3.UP, yaw) * p


func _collide(local_center: Vector3, size: Vector3) -> void:
	map.add_box_collider(_w(local_center), size, yaw)


# ---------------------------------------------------------------------------------------------
# Static shell
# ---------------------------------------------------------------------------------------------

func _build_static() -> void:
	var s := Node3D.new()
	s.name = "GarageStatic"
	s.set_meta("team", team)
	add_child(s)
	var brick: Material = Vic.facade(0, 0.0, 0.3, 0.0)
	var stone: Material = Vic.facade(3, 0.0, 0.2)
	var iron: Material = Steam.iron(1.0)
	var brass: Material = Steam.brass(1.0)
	var copper: Material = Steam.copper(0.0)
	var wood: Material = Steam.wood()
	var deck: Material = Steam.metal(Color(0.11, 0.105, 0.1), 0.0, 0.8, 1.0, 0.65)
	var enamel: Material = Steam.metal(_tc.darkened(0.4), 0.0, 0.5, 0.0, 0.5)
	var lamp: Material = Steam.glow(Color(1.0, 0.78, 0.45), 1.8)

	# Floor, threshold and bay markings.
	Steam.box(s, Vector3(L - 0.9, 0.16, W - 0.5), Vector3(0, 0.08, 0), deck)
	Steam.box(s, Vector3(L - 1.6, 0.04, 0.34), Vector3(0, 0.17, -HW + 0.55), brass)
	Steam.box(s, Vector3(L - 1.6, 0.03, 0.22), Vector3(0, 0.17, 2.2), enamel)
	for b in BAYS:
		Steam.band(s, 2.95, Vector3(float(b.x), 0.18, BAY_Z), brass, 0.12)
		Steam.band(s, 3.2, Vector3(float(b.x), 0.17, BAY_Z), enamel, 0.1)

	# Back wall with plinth, string course and coping.
	Steam.box(s, Vector3(L, WALL_H, 0.7), Vector3(0, WALL_H * 0.5, HW - 0.35), brick)
	Steam.box(s, Vector3(L + 0.2, 0.55, 0.95), Vector3(0, 0.275, HW - 0.4), stone)
	Steam.box(s, Vector3(L + 0.1, 0.2, 0.82), Vector3(0, 1.7, HW - 0.36), stone)
	Steam.box(s, Vector3(L + 0.3, 0.26, 0.95), Vector3(0, WALL_H + 0.13, HW - 0.4), stone)
	_collide(Vector3(0, 1.5, HW - 0.35), Vector3(L, 3.0, 0.7))
	# Side walls.
	for sx in [-1.0, 1.0]:
		var x: float = sx * (HL - 0.35)
		Steam.box(s, Vector3(0.7, WALL_H, W), Vector3(x, WALL_H * 0.5, 0), brick)
		Steam.box(s, Vector3(0.95, 0.55, W + 0.2), Vector3(x + sx * 0.05, 0.275, 0), stone)
		Steam.box(s, Vector3(0.82, 0.2, W), Vector3(x + sx * 0.03, 1.7, 0), stone)
		Steam.box(s, Vector3(0.95, 0.26, W + 0.3), Vector3(x + sx * 0.05, WALL_H + 0.13, 0), stone)
		_collide(Vector3(x, 1.5, 0), Vector3(0.7, 3.0, W))
		# Team banner on the outside face, brass bar on top.
		Steam.box(s, Vector3(0.06, 2.0, 1.3), Vector3(sx * (HL + 0.12), 1.6, 0.0), enamel)
		Steam.box(s, Vector3(0.1, 0.1, 1.55), Vector3(sx * (HL + 0.12), 2.68, 0.0), brass)
	# Front pylons and the header beam: the front stays open, nothing roofs the bay.
	for sx2 in [-1.0, 1.0]:
		var px: float = sx2 * (HL - 0.8)
		var pz: float = -HW + 0.8
		Steam.box(s, Vector3(1.6, 3.9, 1.6), Vector3(px, 1.95, pz), stone)
		Steam.box(s, Vector3(1.95, 0.25, 1.95), Vector3(px, 4.02, pz), stone)
		Steam.cyl(s, 0.12, 0.5, Vector3(px, 4.4, pz), iron, 8)
		Steam.sphere(s, 0.3, Vector3(px, 4.85, pz), lamp)
		_collide(Vector3(px, 2.0, pz), Vector3(1.6, 4.0, 1.6))
	Steam.box(s, Vector3(L - 3.2, 0.45, 0.5), Vector3(0, 3.95, -HW + 0.5), iron)
	Steam.box(s, Vector3(L - 3.2, 0.08, 0.54), Vector3(0, 4.2, -HW + 0.5), brass)
	# Sign board standing on the header (raised so it does not hide the bays from the south).
	for px2 in [-3.0, 3.0]:
		Steam.box(s, Vector3(0.2, 0.55, 0.2), Vector3(px2, 4.45, -HW + 0.5), iron)
	Steam.box(s, Vector3(7.2, 1.0, 0.14), Vector3(0, 4.9, -HW + 0.5), enamel)
	Steam.box(s, Vector3(7.4, 0.1, 0.18), Vector3(0, 5.45, -HW + 0.5), brass)
	Steam.box(s, Vector3(7.4, 0.1, 0.18), Vector3(0, 4.35, -HW + 0.5), brass)
	# Sign plate on the outside of the back wall (the camera looks at it from the south).
	Steam.box(s, Vector3(6.4, 1.75, 0.12), Vector3(0, 1.8, HW + 0.05), enamel)
	Steam.box(s, Vector3(6.6, 0.1, 0.16), Vector3(0, 2.7, HW + 0.05), brass)
	Steam.box(s, Vector3(6.6, 0.1, 0.16), Vector3(0, 0.9, HW + 0.05), brass)

	# Exposed roof steelwork: two slim crane rails and end ties (kept thin so the bays stay visible).
	for sz in [-2.2, 2.2]:
		Steam.box(s, Vector3(L - 1.6, 0.22, 0.22), Vector3(0, 3.25, sz), iron)
		Steam.box(s, Vector3(L - 1.6, 0.04, 0.12), Vector3(0, 3.38, sz), brass)
	for tx in [-7.4, 7.4]:
		Steam.box(s, Vector3(0.24, 0.3, W - 1.0), Vector3(tx, 3.5, 0), iron)
		for k in 4:
			Steam.sphere(s, 0.05, Vector3(tx, 3.68, -2.4 + k * 1.6), brass)

	# Back wall pipework with flanges and a gauge.
	Steam.pipe(s, _w(Vector3(-8.0, 2.35, HW - 0.8)), _w(Vector3(8.0, 2.35, HW - 0.8)), 0.2, copper, brass)
	Steam.pipe(s, _w(Vector3(-8.0, 1.95, HW - 0.8)), _w(Vector3(8.0, 1.95, HW - 0.8)), 0.13, iron, brass)
	for rx in [-6.2, 6.2]:
		Steam.pipe(s, _w(Vector3(rx, 0.2, HW - 0.8)), _w(Vector3(rx, 2.35, HW - 0.8)), 0.17, copper, brass)
	var gauge := Steam.cyl(s, 0.3, 0.1, Vector3(-4.4, 1.3, HW - 0.72), brass, 20)
	gauge.rotation.x = PI * 0.5
	var face := Steam.cyl(s, 0.24, 0.04, Vector3(-4.4, 1.3, HW - 0.78), Steam.glow(Color(1.0, 0.9, 0.7), 0.9), 20)
	face.rotation.x = PI * 0.5

	# Parts rack against the back wall: shelves of crates, brass cylinders, coils and a core jar.
	var rz := HW - 1.3
	for ux in [-1.7, 1.7]:
		for uz in [-0.42, 0.42]:
			Steam.box(s, Vector3(0.1, 2.0, 0.1), Vector3(ux, 1.0, rz + uz), iron)
	for sy in [0.72, 1.38, 2.0]:
		Steam.box(s, Vector3(3.55, 0.07, 1.0), Vector3(0, sy, rz), iron)
	for k in 7:
		var ix: float = -1.4 + k * 0.47
		for row in 3:
			var sy2: float = [0.72, 1.38, 2.0][row] + 0.04
			var kind: int = (k + row * 2) % 4
			match kind:
				0:
					Steam.box(s, Vector3(0.38, 0.34, 0.4), Vector3(ix, sy2 + 0.17, rz), wood).rotation.y = rng.randf_range(-0.2, 0.2)
				1:
					Steam.cyl(s, 0.16, 0.5, Vector3(ix, sy2 + 0.25, rz), brass, 14)
				2:
					var coil := Steam.band(s, 0.2, Vector3(ix, sy2 + 0.22, rz), copper, 0.14)
					coil.rotation.x = PI * 0.5
				_:
					Steam.sphere(s, 0.17, Vector3(ix, sy2 + 0.2, rz), Steam.glow(Color(0.55, 1.0, 0.65), 1.2))
	_collide(Vector3(0, 1.0, rz), Vector3(3.6, 2.2, 1.0))

	# Workbench with a vise, an anvil and a tool chest (back left).
	var bx := -6.7
	var bz := HW - 1.2
	Steam.box(s, Vector3(2.7, 0.12, 1.0), Vector3(bx, 0.95, bz), wood)
	for lx in [-1.2, 1.2]:
		for lz in [-0.4, 0.4]:
			Steam.box(s, Vector3(0.12, 0.9, 0.12), Vector3(bx + lx, 0.45, bz + lz), iron)
	Steam.box(s, Vector3(0.34, 0.3, 0.34), Vector3(bx - 1.0, 1.16, bz), iron)
	Steam.box(s, Vector3(0.5, 0.18, 0.3), Vector3(bx + 0.2, 1.1, bz - 0.1), brass)
	Steam.box(s, Vector3(0.9, 0.3, 0.5), Vector3(bx + 0.8, 1.16, bz + 0.1), enamel)
	_collide(Vector3(bx, 0.9, bz), Vector3(2.7, 1.8, 1.0))
	# Boiler tank and stack (back right).
	var tx2 := 6.8
	var tank := Steam.cyl(s, 0.75, 2.6, Vector3(tx2, 1.0, HW - 1.3), copper, 20)
	tank.rotation.z = PI * 0.5
	for k in 3:
		var bnd := Steam.band(s, 0.79, Vector3(tx2 - 0.9 + k * 0.9, 1.0, HW - 1.3), brass, 0.12)
		bnd.rotation.z = PI * 0.5
	Steam.sphere(s, 0.34, Vector3(tx2 + 1.35, 1.0, HW - 1.3), brass)
	Steam.cyl(s, 0.17, 1.5, Vector3(tx2 + 0.4, 2.35, HW - 1.3), iron, 12)
	Steam.cyl(s, 0.24, 0.12, Vector3(tx2 + 0.4, 3.12, HW - 1.3), brass, 12)
	for lx2 in [-0.9, 0.9]:
		Steam.box(s, Vector3(0.14, 0.35, 0.9), Vector3(tx2 + lx2, 0.22, HW - 1.3), iron)
	_collide(Vector3(tx2, 1.0, HW - 1.3), Vector3(3.0, 2.0, 1.6))
	# Drums and crates in the front corners.
	var drum_mats: Array = [copper, iron, enamel]
	for k in 3:
		var dx: float = -7.8 + (k % 2) * 0.95 + (0.4 if k == 2 else 0.0)
		var dz: float = -HW + 1.1 + (k / 2) * 0.9
		Steam.cyl(s, 0.42, 1.0, Vector3(dx, 0.66, dz), drum_mats[k], 16)
		Steam.band(s, 0.43, Vector3(dx, 0.4, dz), brass, 0.07)
		Steam.band(s, 0.43, Vector3(dx, 0.92, dz), brass, 0.07)
	for k in 3:
		var cx: float = 7.4 - (k % 2) * 0.9
		var cz: float = -HW + 1.2 + (k / 2) * 0.95
		Steam.box(s, Vector3(0.8, 0.8, 0.8), Vector3(cx, 0.56, cz), wood).rotation.y = rng.randf_range(-0.15, 0.15)
	Steam.box(s, Vector3(0.7, 0.7, 0.7), Vector3(7.0, 1.28, -HW + 1.2), wood)
	_collide(Vector3(-7.4, 0.8, -HW + 1.5), Vector3(2.2, 1.6, 1.8))
	_collide(Vector3(7.1, 0.8, -HW + 1.5), Vector3(2.0, 1.6, 1.8))
	map._merge_static(s)


# ---------------------------------------------------------------------------------------------
# Live parts
# ---------------------------------------------------------------------------------------------

func _build_live() -> void:
	var key := OmniLight3D.new()
	key.light_color = Color(1.0, 0.74, 0.42)
	key.light_energy = 2.4
	key.omni_range = 13.0
	key.position = Vector3(0, 3.2, 0)
	key.shadow_enabled = false
	add_child(key)
	var floor_l := OmniLight3D.new()
	floor_l.light_color = _tc.lightened(0.15)
	floor_l.light_energy = 1.1
	floor_l.omni_range = 9.0
	floor_l.position = Vector3(0, 0.6, -2.4)
	floor_l.shadow_enabled = false
	add_child(floor_l)
	_build_gears()
	_build_bays()
	_build_arms()
	_build_crane()
	_build_signs()
	Steam.steam(self, Vector3(6.8 + 0.4, 3.3, HW - 1.3), 0.7, 0.12)
	Steam.steam(self, Vector3(-8.1, 2.6, 1.0), 0.45, 0.1, Vector3(0.4, 0, 0))


func _build_gears() -> void:
	var brass_m: Material = Steam.brass(1.0)
	var iron_m: Material = Steam.iron(1.0)
	for sx in [-1.0, 1.0]:
		var x: float = sx * (HL - 0.78)
		var specs: Array = [[1.0, 14, 1.25, 0.5], [0.7, 10, -0.46, -0.714]]
		for e in specs:
			var piv := Node3D.new()
			piv.position = Vector3(x, 1.85, float(e[2]))
			piv.rotation.z = PI * 0.5
			add_child(piv)
			Steam.gear(piv, Vector3.ZERO, Vector3.ZERO, float(e[0]), brass_m if int(e[1]) == 14 else iron_m, int(e[1]))
			_gears.append({"node": piv, "speed": float(e[3]) * sx})


func _make_mech(b: Dictionary) -> Node3D:
	var scene := load("res://assets/mechs/%s.fbx" % str(b.model)) as PackedScene
	if scene == null:
		return null
	var mech: Node3D = scene.instantiate()
	mech.scale = Vector3.ONE * float(b.scale)
	var tex := load("res://assets/mechs/%s_Texture.png" % str(b.model)) as Texture2D
	var mat := ShaderMaterial.new()
	mat.shader = MECH_SHADER
	mat.set_shader_parameter("albedo_tex", tex)
	Steam.Tex.detail(mat)
	mat.set_shader_parameter("enamel", Color(0.1, 0.22, 0.5) if team == D.TEAM_BLUE else Color(0.5, 0.1, 0.08))
	mat.set_shader_parameter("team_glow", _tc)
	Parts.apply_palette(mat, str(b.frame), team)
	for mi in mech.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).material_override = mat
	var aps := mech.find_children("*", "AnimationPlayer", true, false)
	if aps.size() > 0:
		var ap := aps[0] as AnimationPlayer
		for n in ["Idle", "Idle_Holding"]:
			if ap.has_animation(n):
				ap.get_animation(n).loop_mode = Animation.LOOP_LINEAR
				ap.play(n)
				ap.speed_scale = 0.35
				break
	return mech


func _build_bays() -> void:
	var iron: Material = Steam.iron(1.0)
	var brass: Material = Steam.brass(1.0)
	var ring: Material = Steam.glow(_tc.lightened(0.2), 1.4)
	for i in BAYS.size():
		var b: Dictionary = BAYS[i]
		var lift := Node3D.new()
		lift.position = Vector3(float(b.x), 0.2, BAY_Z)
		add_child(lift)
		Steam.cyl(lift, 2.35, 0.34, Vector3.ZERO, iron, 32)
		Steam.band(lift, 2.38, Vector3(0, 0.17, 0), brass, 0.14)
		Steam.band(lift, 1.95, Vector3(0, 0.19, 0), ring, 0.1)
		for k in 4:
			var a := TAU * float(k) / 4.0 + PI * 0.25
			Steam.cyl(lift, 0.14, 0.5, Vector3(cos(a) * 1.9, -0.28, sin(a) * 1.9), brass, 8)
		var mech := _make_mech(b)
		var sk: Skeleton3D = null
		var torso := Vector3(float(b.x), 2.1, BAY_Z)
		if mech != null:
			mech.position = Vector3(0, 0.17, 0)
			lift.add_child(mech)
			var sks := mech.find_children("*", "Skeleton3D", true, false)
			if sks.size() > 0:
				sk = sks[0] as Skeleton3D
				var bi := sk.find_bone("Chest")
				if bi >= 0:
					torso = to_local((sk.global_transform * sk.get_bone_global_rest(bi)).origin)
		var label := Label3D.new()
		label.position = Vector3(float(b.x), 5.0, BAY_Z)
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.pixel_size = 0.0072
		label.font_size = 56
		label.outline_size = 12
		label.modulate = Color(1.0, 0.84, 0.5)
		label.outline_modulate = Color(0.08, 0.05, 0.03)
		label.shaded = false
		label.visible = false
		add_child(label)
		_bays.append({"lift": lift, "mech": mech, "sk": sk, "label": label, "x": float(b.x),
			"sc": float(b.scale) / 0.6, "state": "wait", "next": 1.5 + 3.4 * float(i), "end": 0.0,
			"dev": null, "torso": torso, "focus": torso, "phase": float(i) * 1.9})
		_collide(Vector3(float(b.x), 1.5, BAY_Z), Vector3(4.2, 3.0, 4.2))


func _arm_part(parent: Node3D, length: float, radius: float) -> Node3D:
	var seg := Node3D.new()
	parent.add_child(seg)
	Steam.cyl(seg, radius, length, Vector3(0, length * 0.5, 0), Steam.iron(1.0), 12)
	Steam.band(seg, radius * 1.25, Vector3(0, length * 0.18, 0), Steam.brass(), 0.08)
	Steam.band(seg, radius * 1.25, Vector3(0, length * 0.82, 0), Steam.brass(), 0.08)
	Steam.sphere(seg, radius * 1.5, Vector3(0, length, 0), Steam.brass(1.0))
	return seg


func _build_arms() -> void:
	var iron: Material = Steam.iron(1.0)
	var brass: Material = Steam.brass(1.0)
	var spark_mat: Material = Steam.glow(Color(1.0, 0.7, 0.3), 8.0)
	var spark_mesh := SphereMesh.new()
	spark_mesh.radius = 0.5
	spark_mesh.height = 1.0
	spark_mesh.radial_segments = 4
	spark_mesh.rings = 2
	var n := 0
	for i in BAYS.size():
		var bx: float = float(BAYS[i].x)
		for side in [-1.0, 1.0]:
			var base := Vector3(bx + side * 3.0, 0.0, BAY_Z + (0.3 if side < 0.0 else -0.3))
			Steam.cyl(self, 0.34, 0.2, base + Vector3(0, 0.1, 0), brass, 16)
			Steam.cyl(self, 0.24, 1.3, base + Vector3(0, 0.85, 0), iron, 14)
			var seg1 := _arm_part(self, ARM_L1, 0.15)
			var seg2 := _arm_part(self, ARM_L2, 0.12)
			var tool := Node3D.new()
			seg2.add_child(tool)
			tool.position = Vector3(0, ARM_L2, 0)
			Steam.cyl(tool, 0.07, 0.5, Vector3(0, 0.25, 0), Steam.copper(), 8, 0.03)
			Steam.sphere(tool, 0.07, Vector3(0, 0.52, 0), Steam.glow(Color(1.0, 0.85, 0.5), 3.0))
			var light := OmniLight3D.new()
			light.light_color = Color(1.0, 0.8, 0.5)
			light.light_energy = 0.0
			light.omni_range = 5.0
			light.shadow_enabled = false
			light.position = Vector3(0, 0.6, 0)
			tool.add_child(light)
			var sparks := CPUParticles3D.new()
			sparks.amount = 14
			sparks.lifetime = 0.45
			sparks.local_coords = false
			sparks.direction = Vector3.UP
			sparks.spread = 100.0
			sparks.initial_velocity_min = 1.5
			sparks.initial_velocity_max = 4.0
			sparks.gravity = Vector3(0, -9, 0)
			sparks.scale_amount_min = 0.03
			sparks.scale_amount_max = 0.07
			sparks.mesh = spark_mesh
			sparks.material_override = spark_mat
			sparks.position = Vector3(0, 0.6, 0)
			sparks.emitting = false
			tool.add_child(sparks)
			_arms.append({"shoulder": base + Vector3(0, 1.5, 0), "seg1": seg1, "seg2": seg2, "tool": tool,
				"light": light, "sparks": sparks, "bay": i, "side": side, "phase": float(n) * 1.7})
			n += 1


func _build_crane() -> void:
	var iron: Material = Steam.iron(1.0)
	var brass: Material = Steam.brass(1.0)
	var bridge := Node3D.new()
	bridge.position = Vector3(0, 3.0, 0)
	add_child(bridge)
	Steam.box(bridge, Vector3(0.36, 0.3, 5.2), Vector3.ZERO, iron)
	for sz in [-2.2, 2.2]:
		Steam.box(bridge, Vector3(0.55, 0.42, 0.5), Vector3(0, 0.22, sz), brass)
	var trolley := Node3D.new()
	trolley.position = Vector3(0, -0.28, 0)
	bridge.add_child(trolley)
	Steam.box(trolley, Vector3(0.7, 0.3, 0.7), Vector3.ZERO, brass)
	Steam.cyl(trolley, 0.035, 1.5, Vector3(0, -0.85, 0), iron, 6)
	var load_n := Node3D.new()
	load_n.position = Vector3(0, -1.7, 0)
	trolley.add_child(load_n)
	Steam.band(load_n, 0.16, Vector3(0, 0.2, 0), brass, 0.06)
	Steam.box(load_n, Vector3(1.3, 0.14, 0.9), Vector3(0, -0.1, 0), iron)
	Steam.box(load_n, Vector3(1.36, 0.06, 0.96), Vector3(0, -0.02, 0), brass)
	for k in 4:
		Steam.sphere(load_n, 0.05, Vector3(-0.5 + k * 0.33, -0.02, 0.4), brass)
	_crane = {"bridge": bridge, "trolley": trolley, "load": load_n}


func _build_signs() -> void:
	var front := Label3D.new()
	front.text = "HARDWARE BAY"
	front.position = Vector3(0, 4.9, -HW + 0.36)
	front.rotation.y = PI
	_style_sign(front, 130, 0.0095)
	add_child(front)
	var back := Label3D.new()
	back.text = "HARDWARE BAY\nSHOP  [P]"
	back.position = Vector3(0, 1.8, HW + 0.13)
	_style_sign(back, 96, 0.0095)
	add_child(back)


func _style_sign(l: Label3D, size: int, px: float) -> void:
	l.font_size = size
	l.pixel_size = px
	l.outline_size = 10
	l.modulate = Color(1.0, 0.86, 0.55)
	l.outline_modulate = Color(0.05, 0.03, 0.02)
	l.shaded = false
	l.double_sided = false


# ---------------------------------------------------------------------------------------------
# Animation
# ---------------------------------------------------------------------------------------------

func _process(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam != null and cam.global_position.distance_to(global_position) > 95.0:
		return
	_t += delta
	for g in _gears:
		(g.node as Node3D).rotate_object_local(Vector3.UP, float(g.speed) * delta)
	if not _crane.is_empty():
		(_crane.bridge as Node3D).position.x = sin(_t * 0.16) * 0.6
		(_crane.trolley as Node3D).position.z = sin(_t * 0.23 + 1.0) * 1.6
		(_crane.load as Node3D).rotation.y = sin(_t * 0.5) * 0.4
	for b in _bays:
		_tick_bay(b, delta)
	for a in _arms:
		_tick_arm(a)


func _tick_bay(b: Dictionary, delta: float) -> void:
	var lift: Node3D = b.lift
	var want := 0.2 + (0.4 if b.state == "install" else 0.0) + sin(_t * 1.7 + float(b.phase)) * 0.025
	lift.position.y = lerpf(lift.position.y, want, clampf(delta * 3.0, 0.0, 1.0))
	if b.state == "wait" and _t >= float(b.next):
		_begin_install(b)
	elif b.state == "install" and _t >= float(b.end):
		_end_install(b)


func _begin_install(b: Dictionary) -> void:
	if _ids.is_empty():
		b.next = _t + 10.0
		return
	var id: String = str(_ids[rng.randi() % _ids.size()])
	var it: Dictionary = D.ITEMS[id]
	var fam: String = str(it.family)
	var dev := Hardware.build(fam, int(it.tier), team)
	var lift: Node3D = b.lift
	lift.add_child(dev)
	var sc: float = float(b.sc)
	var sk: Skeleton3D = b.sk
	var lp := Vector3(0, 2.0, 0)
	var basis := Basis.IDENTITY
	if sk != null:
		var m: Array = Hardware.mount_for(fam, sk)
		var bi := sk.find_bone(str(m[0]))
		var wpos: Vector3 = lift.global_position + Vector3(0, 2.0, 0)
		if bi >= 0:
			wpos = (sk.global_transform * sk.get_bone_global_rest(bi)).origin
		lp = lift.global_transform.affine_inverse() * wpos + (m[1] as Vector3) * sc
		basis = m[2]
	dev.transform = Transform3D(basis, lp)
	dev.scale = Vector3.ONE * sc
	var dur: float = Hardware.assemble(dev, 1.8, 0.5)
	b.dev = dev
	b.focus = to_local(dev.global_position)
	b.state = "install"
	b.end = _t + dur + 3.8
	var lbl: Label3D = b.label
	lbl.text = "INSTALLING\n%s" % str(it.name)
	lbl.visible = true


func _end_install(b: Dictionary) -> void:
	var dev = b.dev
	if dev != null and is_instance_valid(dev):
		var tw: Tween = (dev as Node3D).create_tween()
		tw.tween_property(dev, "scale", Vector3.ONE * 0.02, 0.45)
		tw.tween_callback((dev as Node3D).queue_free)
	b.dev = null
	b.state = "wait"
	b.next = _t + 3.0 + rng.randf() * 2.0
	(b.label as Label3D).visible = false
	b.focus = b.torso


func _tick_arm(a: Dictionary) -> void:
	var bay: Dictionary = _bays[int(a.bay)]
	var installing: bool = bay.state == "install"
	var ph: float = float(a.phase)
	var side: float = float(a.side)
	var center: Vector3 = bay.focus if installing else bay.torso
	var ang := _t * 0.8 * side + ph
	var wide := 0.55 if installing else 1.0
	var target: Vector3 = center + Vector3(cos(ang) * wide, sin(_t * 1.3 + ph) * 0.4, sin(ang) * wide)
	var s: Vector3 = a.shoulder
	var to := target - s
	var d := clampf(to.length(), 0.3, ARM_L1 + ARM_L2 - 0.08)
	var dir := to.normalized()
	var tip := s + dir * d
	var along := (ARM_L1 * ARM_L1 - ARM_L2 * ARM_L2 + d * d) / (2.0 * d)
	var h := sqrt(maxf(ARM_L1 * ARM_L1 - along * along, 0.0))
	var pole := Vector3(side * 0.5, 1.0, 0.0)
	pole = (pole - dir * pole.dot(dir)).normalized()
	var elbow := s + dir * along + pole * h
	_aim_y(a.seg1, s, elbow)
	_aim_y(a.seg2, elbow, tip)
	var weld: bool = installing or sin(_t * 0.9 + ph) > 0.35
	var light: OmniLight3D = a.light
	light.light_energy = (3.2 + randf() * 2.0) if weld else 0.0
	(a.sparks as CPUParticles3D).emitting = weld


func _aim_y(node: Node3D, from: Vector3, to: Vector3) -> void:
	var y := (to - from).normalized()
	var ref := Vector3.FORWARD if absf(y.z) < 0.9 else Vector3.RIGHT
	var x := y.cross(ref).normalized()
	var z := x.cross(y).normalized()
	node.transform = Transform3D(Basis(x, y, z), from)
