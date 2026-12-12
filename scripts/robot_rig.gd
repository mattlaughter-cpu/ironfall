extends RefCounted
## Humanoid automaton rig for heroes whose spec has "rig": "robot" (RobotExpressive, CC0 by
## Quaternius). Re-skins the toy robot as a Victorian automaton: brass shell, gunmetal joints, a
## glowing lantern head with its own light, a long-barrelled rifle carried in both hands, a
## holstered pepperbox pistol and a voltaic capacitor backpack. The model has no shooting
## animation, so an ArmPose skeleton modifier raises the arms onto the rifle after the clip
## plays: shouldered when firing or charging a shot, held at the low ready otherwise.

const D = preload("res://scripts/data.gd")
const Steam = preload("res://scripts/steam.gd")
const ROBOT_SHADER := preload("res://shaders/robot.gdshader")
const TARGET_HEIGHT := 4.1   # metres, at spec scale 1.0 (scaled by spec.scale / 0.8)

var hero
var model: Node3D
var skeleton: Skeleton3D
var rifle: Node3D            # top-level, follows the right hand + hero facing
var muzzle: Node3D
var head_light: OmniLight3D
var pose: ArmPose
var aim := 0.0               # 0 = low ready, 1 = shouldered
var aim_hold := 0.0          # seconds to stay shouldered
var _kick := 0.0
var hand_r := Vector3.INF    # solved hand positions (world), written by ArmPose
var hand_l := Vector3.INF
var _head_mat: ShaderMaterial
var _t := 0.0


func _init(h, m: Node3D) -> void:
	hero = h
	model = m
	var sks := m.find_children("*", "Skeleton3D", true, false)
	skeleton = sks[0] if sks.size() > 0 else null
	_skin()
	_fit()
	if skeleton:
		pose = ArmPose.new()
		pose.rig = self
	_build_kit()


## Scale the model to a mech-like height (the glTF is authored in centimetres-ish units).
func _fit() -> void:
	# Bounds in the model's own space (the hero may not be in the tree yet, so walk the parents).
	var aabb := AABB()
	var first := true
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		var t := Transform3D()
		var n: Node = mi
		while n != null and n != model:
			if n is Node3D:
				t = (n as Node3D).transform * t
			n = n.get_parent()
		var b: AABB = t * (mi as MeshInstance3D).get_aabb()
		aabb = b if first else aabb.merge(b)
		first = false
	var h := maxf(aabb.size.y, 0.0001)
	var want: float = TARGET_HEIGHT * float(hero.spec.scale) / 0.8
	model.scale = Vector3.ONE * (want / h)


func _skin() -> void:
	var tc: Color = D.TEAM_COLORS[hero.team]
	var mats := {}
	# Brass shell, gunmetal joints, lantern-glass face.
	mats["Main"] = _mat(Color(0.74, 0.55, 0.28), 0.9, 0.3, tc)
	mats["Grey"] = _mat(Color(0.2, 0.19, 0.18), 0.8, 0.45, tc)
	_head_mat = _mat(Color(1.0, 0.8, 0.45), 0.0, 0.2, Color(1.0, 0.42, 0.08).lerp(tc, 0.12))
	_head_mat.set_shader_parameter("glow", 2.4)
	mats["Black"] = _head_mat
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		var m: MeshInstance3D = mi
		if m.name == "Head":
			_head_mesh = m
		for s in m.mesh.get_surface_count():
			var src = m.mesh.surface_get_material(s)
			var key: String = src.resource_name if src else "Main"
			m.set_surface_override_material(s, mats.get(key, mats["Main"]))


func _mat(c: Color, metal: float, rough: float, glow_col: Color) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = ROBOT_SHADER
	preload("res://scripts/tex.gd").detail(m)
	m.set_shader_parameter("base_color", c)
	m.set_shader_parameter("metal", metal)
	m.set_shader_parameter("rough", rough)
	m.set_shader_parameter("glow_color", glow_col)
	return m


func _bone_node(bone: String, offset: Vector3 = Vector3.ZERO) -> Node3D:
	var ba := BoneAttachment3D.new()
	ba.bone_name = bone
	skeleton.add_child(ba)
	var n := Node3D.new()
	n.position = offset
	ba.add_child(n)
	return n


func _build_kit() -> void:
	var tc: Color = D.TEAM_COLORS[hero.team]
	var brass := Steam.brass(1.0)
	var iron := Steam.iron(1.0)
	var copper := Steam.copper()
	var wood := Steam.wood()
	var glow := Steam.glow(tc.lightened(0.3), 3.0)
	var lens := Steam.glow(Color(1.0, 0.35, 0.2), 4.0)
	# --- Lantern head light ------------------------------------------------------------------
	if skeleton and skeleton.find_bone("Head_2") >= 0:
		var hn := _bone_node("Head_2")
		head_light = OmniLight3D.new()
		head_light.light_color = Color(1.0, 0.78, 0.45).lerp(tc, 0.35)
		head_light.light_energy = 2.6
		head_light.omni_range = 7.0
		head_light.shadow_enabled = false
		hn.add_child(head_light)
		head_light.position = Vector3(0, 0.0, 0.01)
	# --- Rifle: a top-level node we place on the right hand every frame -----------------------
	rifle = Node3D.new()
	rifle.top_level = true
	hero.add_child(rifle)
	var r := Node3D.new()           # local +Z = barrel direction
	rifle.add_child(r)
	var along := func(parent: Node3D, rad: float, length: float, z: float, mat: Material, segs: int = 12) -> MeshInstance3D:
		var c := Steam.cyl(parent, rad, length, Vector3.ZERO, mat, segs)
		c.rotation.x = PI * 0.5
		c.position = Vector3(0, 0, z)
		return c
	along.call(r, 0.05, 1.9, 1.15, iron)                 # long barrel
	along.call(r, 0.085, 0.16, 2.08, brass)              # muzzle brake
	along.call(r, 0.075, 0.12, 0.55, brass)              # barrel bands
	along.call(r, 0.075, 0.12, 1.35, brass)
	Steam.box(r, Vector3(0.16, 0.2, 0.75), Vector3(0, -0.02, 0.0), iron)       # receiver
	Steam.box(r, Vector3(0.13, 0.26, 0.7), Vector3(0, -0.1, -0.62), wood)      # stock
	Steam.box(r, Vector3(0.12, 0.3, 0.12), Vector3(0, -0.22, -0.12), wood)     # grip
	Steam.box(r, Vector3(0.12, 0.1, 0.55), Vector3(0, -0.06, 0.62), wood)      # fore-end
	var scope := Node3D.new()
	scope.position = Vector3(0, 0.2, 0.05)
	r.add_child(scope)
	along.call(scope, 0.06, 0.8, 0.0, brass)
	along.call(scope, 0.08, 0.1, 0.42, brass)
	var lens_m := along.call(scope, 0.065, 0.02, 0.48, lens) as MeshInstance3D
	lens_m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	Steam.box(r, Vector3(0.05, 0.12, 0.05), Vector3(0, 0.12, -0.1), brass)
	Steam.box(r, Vector3(0.05, 0.12, 0.05), Vector3(0, 0.12, 0.2), brass)
	var coil := along.call(r, 0.07, 0.28, 0.9, copper) as MeshInstance3D       # capacitor coil on the barrel
	coil.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var cell := Steam.sphere(r, 0.06, Vector3(0, 0.1, 0.9), glow)
	cell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	muzzle = Node3D.new()
	muzzle.position = Vector3(0, 0, 2.2)
	r.add_child(muzzle)
	if skeleton == null:
		return
	# --- Holstered pepperbox pistol on the right hip -----------------------------------------
	if skeleton.find_bone("Body") >= 0:
		var hip := _bone_node("Body")
		var hol := Node3D.new()
		hip.add_child(hol)
		Steam.box(hol, Vector3(0.18, 0.5, 0.26), Vector3(-0.0, 0.0, 0.0), Steam.metal(Color(0.3, 0.17, 0.08), 0.0, 0.6, 0.0, 0.7))
		var pb := Steam.cyl(hol, 0.1, 0.35, Vector3(0, 0.35, 0), iron, 8)
		pb.rotation.z = 0.1
		Steam.box(hol, Vector3(0.1, 0.24, 0.14), Vector3(0, 0.55, -0.06), wood)
		_hip = hol
	# --- Voltaic capacitor backpack ------------------------------------------------------------
	var back_bone := "Torso_2" if skeleton.find_bone("Torso_2") >= 0 else "Body"
	var bk := _bone_node(back_bone)
	var pack := Node3D.new()
	bk.add_child(pack)
	_pack = pack
	Steam.box(pack, Vector3(0.85, 0.95, 0.4), Vector3.ZERO, iron)
	for sx in [-1.0, 1.0]:
		var jar := Steam.cyl(pack, 0.16, 0.7, Vector3(0.25 * sx, 0.05, -0.28), Steam.glow(tc.lightened(0.2), 2.2), 12)
		jar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		Steam.band(pack, 0.17, Vector3(0.25 * sx, 0.38, -0.28), brass, 0.08)
		Steam.band(pack, 0.17, Vector3(0.25 * sx, -0.28, -0.28), brass, 0.08)
	Steam.cyl(pack, 0.03, 0.9, Vector3(0.35, 0.9, -0.1), brass, 6)   # aerial
	Steam.sphere(pack, 0.07, Vector3(0.35, 1.37, -0.1), glow)


var _hip: Node3D
var _head_mesh: MeshInstance3D
var _pack: Node3D
var _pack_placed := false


## Attach offsets need the bone's orientation, which we only know once the skeleton has posed;
## place the backpack and holster relative to the model's own axes on the first update.
func _place_attachments() -> void:
	if _pack_placed or skeleton == null:
		return
	_pack_placed = true
	# The toy robot's head is huge: shrink it to 78% about the bottom of the head (the neck).
	if _head_mesh:
		var wb: AABB = _head_mesh.global_transform * _head_mesh.get_aabb()
		var bottom := Vector3(wb.get_center().x, wb.position.y, wb.get_center().z)
		var parent := _head_mesh.get_parent() as Node3D
		var pl: Vector3 = parent.global_transform.affine_inverse() * bottom
		_head_mesh.position = pl + (_head_mesh.position - pl) * 0.78
		_head_mesh.scale *= 0.78
	var mb: Basis = model.global_transform.basis.orthonormalized()
	var s: float = float(hero.spec.scale) / 0.8
	for pair in [[_pack, Vector3(0, 0.1, -0.45)], [_hip, Vector3(-0.68, -0.45, 0.05)]]:
		var n: Node3D = pair[0]
		if n == null:
			continue
		var anchor: Vector3 = (n.get_parent() as Node3D).global_position
		# Set the world transform once; the bone attachment carries it from then on.
		n.global_transform = Transform3D(mb.scaled(Vector3.ONE * s), anchor + mb * (pair[1] * s))


func shoulder(t: float = 1.2) -> void:
	aim_hold = maxf(aim_hold, t)


func kick() -> void:
	_kick = 1.0
	shoulder(1.2)


func muzzle_pos() -> Vector3:
	return muzzle.global_position if muzzle else hero.global_position + Vector3(0, 3, 0)


func update(delta: float) -> void:
	_t += delta
	if pose and skeleton:
		pose._apply(skeleton)
	if not _pack_placed and _t > 0.05:
		_place_attachments()
	aim_hold = maxf(0.0, aim_hold - delta)
	var want := 1.0 if (aim_hold > 0.0 or hero.get("channel_t") > 0.0) else 0.0
	aim = move_toward(aim, want, delta * 5.0)
	_kick = move_toward(_kick, 0.0, delta * 6.0)
	if pose:
		pose.active = hero.alive
	rifle.visible = hero.visible and hero.alive
	if head_light:
		head_light.visible = hero.alive
		head_light.light_energy = 2.4 + 0.5 * sin(_t * 9.0) * (1.0 if hero.buffs.has("voltaic") else 0.15)
	if not rifle.visible or skeleton == null:
		return
	# Rifle sits in the right hand, pointing along the hero's facing, pitched down at low ready.
	var hp: Vector3 = hand_r
	if hp == Vector3.INF:
		var hand := skeleton.find_bone("Palm2.R")
		hp = (skeleton.global_transform * skeleton.get_bone_global_pose(hand)).origin
	var s: float = float(hero.spec.scale) / 0.8 * 1.7   # oversized for readability at MOBA zoom
	var yaw := Basis(Vector3.UP, model.global_rotation.y)
	var pitch := lerpf(0.55, 0.02, aim)          # radians down at low ready
	var roll := lerpf(-0.35, 0.0, aim)
	var b := yaw * Basis(Vector3.RIGHT, pitch) * Basis(Vector3.FORWARD, roll)
	rifle.global_transform = Transform3D(b.scaled(Vector3.ONE * s), hp + b * Vector3(0, 0.05, -0.55 - 0.18 * _kick) * s)


## Raises the arms onto the rifle after the animation has posed the skeleton. Each arm is solved
## as a two-bone chain from local poses (cached global poses go stale once a parent moves).
class ArmPose extends SkeletonModifier3D:
	var rig

	func _aim_bone(sk: Skeleton3D, bi: int, parent_global: Transform3D, want_sk: Vector3) -> Transform3D:
		var local := sk.get_bone_pose(bi)
		var g := parent_global * local
		var cur := g.basis.y.normalized()
		if cur.dot(want_sk) < 0.9999:
			g.basis = Basis(Quaternion(cur, want_sk)) * g.basis
			var new_local := parent_global.affine_inverse() * g
			sk.set_bone_pose_rotation(bi, new_local.basis.get_rotation_quaternion())
			g = parent_global * sk.get_bone_pose(bi)
		return g

	func _apply(sk: Skeleton3D) -> void:
		if sk == null or rig == null or not is_instance_valid(rig.model):
			return
		var mb: Basis = rig.model.global_transform.basis.orthonormalized()
		var fwd := mb.z
		var up := mb.y
		var right := -mb.x     # the robot's own right-hand side when facing +Z
		var aim: float = rig.aim
		var pitch := lerpf(0.55, 0.02, aim)
		var aim_dir := (fwd * cos(pitch) - up * sin(pitch)).normalized()
		var inv: Basis = sk.global_transform.basis.orthonormalized().inverse()
		# [upper bone, lower bone, upper target, lower target] in world space.
		var chains := [
			["UpperArm.R", "LowerArm.R", (aim_dir * 0.35 - up * 0.85), (aim_dir * 0.95 - right * 0.2 + up * 0.15)],
			["UpperArm.L", "LowerArm.L", (aim_dir * 0.8 - up * 0.35 + right * 0.55), (aim_dir * 0.9 + right * 0.3 + up * 0.1)],
		]
		for c in chains:
			var ub := sk.find_bone(c[0])
			var lb := sk.find_bone(c[1])
			if ub < 0 or lb < 0:
				continue
			var parent := sk.get_bone_parent(ub)
			var pg: Transform3D = sk.get_bone_global_pose(parent) if parent >= 0 else Transform3D()
			var ug := _aim_bone(sk, ub, pg, (inv * (c[2] as Vector3)).normalized())
			var lg := _aim_bone(sk, lb, ug, (inv * (c[3] as Vector3)).normalized())
			# Remember where the solved hand ended up: outside reads of the skeleton return the
			# un-modified pose, so the rifle is placed from this.
			var palm := sk.find_bone("Palm2.R" if c[0].ends_with(".R") else "Palm2.L")
			if palm >= 0:
				var hw: Vector3 = sk.global_transform * (lg * sk.get_bone_pose(palm)).origin
				if c[0].ends_with(".R"):
					rig.hand_r = hw
				else:
					rig.hand_l = hw
