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
		skeleton.add_child(pose)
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
	# Sniper rifle, built along +Z with the receiver at the origin. Right hand holds the pistol
	# grip, left hand cups under the fore-end (see GRIP_LOCAL / FORE_LOCAL).
	along.call(r, 0.045, 1.9, 1.15, iron)                # long heavy barrel
	along.call(r, 0.085, 0.16, 2.08, brass)              # muzzle brake
	for sz in [-0.04, 0.04]:
		Steam.box(r, Vector3(0.14, 0.012, 0.03), Vector3(0, 0.0, 2.08 + sz * 1.5), iron)   # brake slots
	along.call(r, 0.07, 0.1, 0.45, brass)                # barrel bands
	along.call(r, 0.07, 0.1, 1.5, brass)
	Steam.box(r, Vector3(0.17, 0.21, 0.8), Vector3(0, -0.02, 0.0), iron)       # receiver
	Steam.box(r, Vector3(0.19, 0.04, 0.5), Vector3(0, 0.1, 0.0), brass)        # brass receiver cap / rail
	# Stock: butt, cheek riser, and a brass butt plate.
	Steam.box(r, Vector3(0.13, 0.24, 0.6), Vector3(0, -0.06, -0.72), wood)
	Steam.box(r, Vector3(0.1, 0.08, 0.4), Vector3(0, 0.1, -0.68), wood)
	Steam.box(r, Vector3(0.15, 0.3, 0.04), Vector3(0, -0.06, -1.04), brass)
	# Pistol grip, trigger guard and a box magazine.
	var grip_mi := Steam.box(r, Vector3(0.12, 0.3, 0.12), Vector3(0, -0.24, -0.18), wood)
	grip_mi.rotation.x = -0.28
	Steam.box(r, Vector3(0.03, 0.03, 0.3), Vector3(0, -0.3, 0.02), brass)
	Steam.box(r, Vector3(0.1, 0.22, 0.16), Vector3(0, -0.22, 0.24), iron)
	# Bolt handle on the right side with a brass knob.
	var bolt := Steam.cyl(r, 0.022, 0.24, Vector3(-0.17, 0.03, -0.1), iron, 8)
	bolt.rotation.z = PI * 0.5
	Steam.sphere(r, 0.05, Vector3(-0.29, 0.03, -0.1), brass)
	# Fore-end and a folded bipod under it.
	Steam.box(r, Vector3(0.12, 0.1, 0.62), Vector3(0, -0.06, 0.66), wood)
	for bx in [-0.05, 0.05]:
		var leg := along.call(r, 0.016, 0.55, 1.1, brass, 6) as MeshInstance3D
		leg.position = Vector3(bx, -0.15, 1.1)
	Steam.sphere(r, 0.04, Vector3(0, -0.13, 0.85), brass)
	# Scope: tube, bell and eyepiece, turrets, two mounts. The front lens glows.
	var scope := Node3D.new()
	scope.position = Vector3(0, 0.24, 0.05)
	r.add_child(scope)
	along.call(scope, 0.055, 0.85, 0.0, brass)
	along.call(scope, 0.085, 0.16, 0.46, brass)                 # objective bell
	along.call(scope, 0.07, 0.12, -0.4, brass)                  # eyepiece
	var lens_m := along.call(scope, 0.07, 0.02, 0.55, lens) as MeshInstance3D
	lens_m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	Steam.cyl(scope, 0.03, 0.1, Vector3(0, 0.08, 0.04), iron, 8)          # elevation turret
	var wind := Steam.cyl(scope, 0.03, 0.1, Vector3(-0.08, 0.0, 0.04), iron, 8)   # windage turret
	wind.rotation.z = PI * 0.5
	Steam.box(r, Vector3(0.05, 0.14, 0.07), Vector3(0, 0.15, -0.2), brass)
	Steam.box(r, Vector3(0.05, 0.14, 0.07), Vector3(0, 0.15, 0.28), brass)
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
## Where the hands go, in the rifle's own space (+Z = barrel): right hand on the pistol grip,
## left hand cupped under the fore-end.
const GRIP_LOCAL := Vector3(0.0, -0.26, -0.18)
const FORE_LOCAL := Vector3(0.0, -0.13, 0.66)


## Attach offsets need the bone's orientation, which we only know once the skeleton has posed;
## place the backpack and holster relative to the model's own axes on the first update.
func _place_attachments() -> void:
	if _pack_placed or skeleton == null:
		return
	_pack_placed = true
	# The toy robot's head is a lantern the size of its torso. Shrink it about the
	# neck joint so it stays seated instead of floating off.
	if _head_mesh:
		var wb: AABB = _head_mesh.global_transform * _head_mesh.get_aabb()
		var bottom := Vector3(wb.get_center().x, wb.position.y, wb.get_center().z)
		var parent := _head_mesh.get_parent() as Node3D
		var pl: Vector3 = parent.global_transform.affine_inverse() * bottom
		_head_mesh.position = pl + (_head_mesh.position - pl) * 0.34
		_head_mesh.scale *= 0.34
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


var grip_world := Vector3.INF
var fore_world := Vector3.INF


## Puts the rifle at the shoulder, grip in the right hand and fore-end where the left hand
## reaches. The barrel points along the facing, slightly down at the low ready.
func _place_rifle() -> void:
	if not rifle.visible or skeleton == null or model == null:
		return
	var s := 1.0
	var mb: Basis = model.global_transform.basis.orthonormalized()
	var up := mb.y
	var right := -mb.x
	var pitch := lerpf(0.18, 0.0, aim)
	# The robot's visual forward is its model's +Z yaw, which is what the walk code turns.
	var yaw: float = model.global_rotation.y
	var face := Vector3(sin(yaw), 0.0, cos(yaw))
	var barrel := (face * cos(pitch) - Vector3.UP * sin(pitch)).normalized()
	var arm := skeleton.find_bone("UpperArm.R")
	var shoulder := model.global_position + up * 2.7
	var reach := _span("UpperArm.R", "LowerArm.R") + _span("LowerArm.R", "Palm2.R")
	if reach < 0.3:
		reach = 1.2
	if arm >= 0:
		shoulder = (skeleton.global_transform * skeleton.get_bone_global_pose(arm)).origin
	var low: Vector3 = shoulder + face * reach * 0.55 + right * reach * 0.12 - up * reach * 0.22
	var high: Vector3 = shoulder + face * reach * 0.42 + right * 0.04 - up * 0.02
	var grip: Vector3 = low.lerp(high, aim) - face * (_kick * 0.1)
	rifle.scale = Vector3.ONE
	# Build the basis by hand: look_at() points -Z at the target, and the rifle's barrel is +Z.
	var zb := barrel.normalized()
	var xb := Vector3.UP.cross(zb)
	if xb.length() < 0.001:
		xb = Vector3.RIGHT
	xb = xb.normalized()
	var yb := zb.cross(xb).normalized()
	var gb := Basis(xb, yb, zb).scaled(Vector3.ONE * s)
	rifle.global_transform = Transform3D(gb, grip - gb * GRIP_LOCAL)
	grip_world = grip
	fore_world = rifle.global_transform * FORE_LOCAL


func _span(a_name: String, b_name: String) -> float:
	if skeleton == null:
		return 0.0
	var a := skeleton.find_bone(a_name)
	var b := skeleton.find_bone(b_name)
	if a < 0 or b < 0:
		return 0.0
	var pa: Vector3 = (skeleton.global_transform * skeleton.get_bone_global_pose(a)).origin
	var pb: Vector3 = (skeleton.global_transform * skeleton.get_bone_global_pose(b)).origin
	return pa.distance_to(pb)


## Raises the arms onto the rifle after the animation has posed the skeleton. Each arm is solved
## as a two-bone chain from local poses (cached global poses go stale once a parent moves).
class ArmPose extends SkeletonModifier3D:
	var rig

	func _process_modification() -> void:
		var sk := get_skeleton()
		if sk == null or rig == null or not is_instance_valid(rig.hero) or not rig.hero.alive:
			return
		rig._place_rifle()
		_apply(sk)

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
		if rig.grip_world == Vector3.INF:
			return
		var mb: Basis = rig.model.global_transform.basis.orthonormalized()
		var inv: Basis = sk.global_transform.basis.orthonormalized().inverse()
		_reach(sk, "UpperArm.R", "LowerArm.R", "Palm2.R", rig.grip_world, -mb.x, inv, true)
		_reach(sk, "UpperArm.L", "LowerArm.L", "Palm2.L", rig.fore_world, mb.x, inv, false)


	func _reach(sk: Skeleton3D, upper: String, lower: String, palm_name: String, target: Vector3, elbow_out: Vector3, inv: Basis, is_right: bool) -> void:
		var ub := sk.find_bone(upper)
		var lb := sk.find_bone(lower)
		if ub < 0 or lb < 0 or target == Vector3.INF:
			return
		var parent := sk.get_bone_parent(ub)
		var pg: Transform3D = sk.get_bone_global_pose(parent) if parent >= 0 else Transform3D()
		var shoulder: Vector3 = sk.global_transform * (pg * sk.get_bone_pose(ub)).origin
		var to := target - shoulder
		if to.length() < 0.05:
			return
		var elbow_w: Vector3 = sk.global_transform * sk.get_bone_global_pose(lb).origin
		var palm_i := sk.find_bone(palm_name)
		var palm_w: Vector3 = elbow_w
		if palm_i >= 0:
			palm_w = sk.global_transform * sk.get_bone_global_pose(palm_i).origin
		var l1 := maxf(shoulder.distance_to(elbow_w), 0.05)
		var l2 := maxf(elbow_w.distance_to(palm_w), 0.05)
		var dist := clampf(to.length(), absf(l1 - l2) + 0.02, l1 + l2 - 0.02)
		var cos_a := clampf((l1 * l1 + dist * dist - l2 * l2) / (2.0 * l1 * dist), -1.0, 1.0)
		var sin_a := sqrt(maxf(0.0, 1.0 - cos_a * cos_a))
		var to_n := to.normalized()
		var bend := elbow_out - to_n * elbow_out.dot(to_n)
		if bend.length() < 0.001:
			bend = rig.model.global_transform.basis.y.cross(to_n)
		bend = bend.normalized()
		var upper_dir := (to_n * cos_a + bend * sin_a).normalized()
		var ug := _aim_bone(sk, ub, pg, (inv * upper_dir).normalized())
		var elbow: Vector3 = sk.global_transform * ug.origin
		# The elbow joint is one bone-length along the upper arm, not at the upper bone origin.
		elbow = shoulder + upper_dir * l1
		var lower_dir := target - elbow
		if lower_dir.length() < 0.05:
			lower_dir = to
		var lg := _aim_bone(sk, lb, ug, (inv * lower_dir.normalized()).normalized())
		if palm_i >= 0:
			var hw: Vector3 = sk.global_transform * (lg * sk.get_bone_pose(palm_i)).origin
			if is_right:
				rig.hand_r = hw
			else:
				rig.hand_l = hw
