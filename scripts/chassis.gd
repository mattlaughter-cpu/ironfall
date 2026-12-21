extends RefCounted
## Non-walking platforms. The mech keeps its torso, arms and head, but its legs are folded away
## (leg bones scaled to nothing, leg tracks stripped from its animations) and a procedural chassis
## takes their place:
##   "tracks" - a steam crawler: riveted hull, two caterpillar treads whose links really run
##              round the wheels as it drives, road wheels, boiler + smokestack, a ram plough.
##   "gyro"   - a hovering gyrocopter: brass gondola, two ducted steam rotors, tail fin, downwash.
## Built in the model's own (unscaled) space and parented to the model, so it follows facing/scale.

const Steam = preload("res://scripts/steam.gd")
const D = preload("res://scripts/data.gd")

const LEG_PREFIXES := ["UpperLeg", "LowerLeg", "MidLeg", "Foot", "FootBack", "PoleTarget"]

var kind := ""
var root: Node3D
var model: Node3D
var hero
var _last := Vector3.ZERO
var _speed := 0.0
var _phase := 0.0
var _t := 0.0
var links: Array = []       # [{node, side_x}]
var wheels: Array = []
var rotors: Array = []
var _downwash: Array = []
var perim := 0.0

# Tread geometry (model units).
const TR_LEN := 4.2         # straight run length
const TR_R := 0.72          # end radius
const TR_Y := 0.78          # centre height of the loop
const TR_X := 1.75          # track centre offset from the middle
const LINKS := 26


## Hide the legs of a Quaternius mech so a chassis can replace them. Works on any instance.
static func strip_legs(m: Node3D) -> void:
	var sks := m.find_children("*", "Skeleton3D", true, false)
	if sks.is_empty():
		return
	var sk: Skeleton3D = sks[0]
	for bi in sk.get_bone_count():
		var bn := sk.get_bone_name(bi)
		for pre in LEG_PREFIXES:
			if bn.begins_with(pre):
				sk.set_bone_pose_scale(bi, Vector3.ONE * 0.001)
				break
	var ap_list := m.find_children("*", "AnimationPlayer", true, false)
	if ap_list.is_empty():
		return
	var ap: AnimationPlayer = ap_list[0]
	# Libraries are shared by every instance of the model: duplicate before editing.
	for lib_name in ap.get_animation_library_list():
		var lib: AnimationLibrary = ap.get_animation_library(lib_name).duplicate(true)
		for an in lib.get_animation_list():
			var a: Animation = lib.get_animation(an)
			for ti in range(a.get_track_count() - 1, -1, -1):
				var bone := String(a.track_get_path(ti).get_concatenated_subnames())
				for pre in LEG_PREFIXES:
					if bone.begins_with(pre):
						a.remove_track(ti)
						break
		ap.remove_animation_library(lib_name)
		ap.add_animation_library(lib_name, lib)


## Build the chassis visual under `m` (the mech model). `team` picks the enamel colour.
func _init(m: Node3D, chassis_kind: String, team: int, owner_hero = null) -> void:
	model = m
	kind = chassis_kind
	hero = owner_hero
	strip_legs(m)
	root = Node3D.new()
	root.name = "Chassis"
	m.add_child(root)
	var hip := 2.5
	var sks := m.find_children("*", "Skeleton3D", true, false)
	if not sks.is_empty():
		var sk: Skeleton3D = sks[0]
		var bi := sk.find_bone("UpperLeg.L")
		if bi >= 0:
			# Bone rest is in skeleton space; walk up to the model to get model-space height.
			var t := Transform3D()
			var n: Node = sk
			while n != null and n != m:
				if n is Node3D:
					t = (n as Node3D).transform * t
				n = n.get_parent()
			hip = (t * sk.get_bone_global_rest(bi)).origin.y
	match kind:
		"tracks":
			_build_tracks(team, hip)
		"gyro":
			_build_gyro(team, hip)
		"rockets":
			_build_rockets(team, hip)
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	if m.is_inside_tree():
		_last = m.global_position


func _enamel(team: int) -> Material:
	return Steam.metal(D.TEAM_ENAMEL[clampi(team, 0, 2)], 0.0, 0.35, 1.0, 0.45)


# --- Crawler -----------------------------------------------------------------------------------

func _build_tracks(team: int, hip: float) -> void:
	var iron := Steam.iron(1.0)
	var brass := Steam.brass(1.0)
	var copper := Steam.copper()
	var dark := Steam.metal(Color(0.07, 0.065, 0.06), 0.0, 0.8, 0.6, 0.2)
	var enamel := _enamel(team)
	perim = 2.0 * TR_LEN + TAU * TR_R
	for sx in [-1.0, 1.0]:
		var x: float = TR_X * sx
		# Road wheels + sprocket/idler.
		for k in 5:
			var z := lerpf(-TR_LEN * 0.5, TR_LEN * 0.5, k / 4.0)
			var r := TR_R * (0.92 if k == 0 or k == 4 else 0.55)
			var y := TR_Y if k == 0 or k == 4 else TR_Y - TR_R + r + 0.02
			var w := Steam.cyl(root, r, 0.55, Vector3(x, y, z), iron if k % 2 == 0 else dark, 14)
			w.rotation.z = PI * 0.5
			Steam.cyl(w, r * 0.45, 0.6, Vector3.ZERO, brass, 10)
			wheels.append(w)
		# Tread links running round the loop.
		for i in LINKS:
			var l := Steam.box(root, Vector3(0.72, 0.12, perim / LINKS * 0.82), Vector3.ZERO, dark)
			Steam.box(l, Vector3(0.74, 0.05, 0.08), Vector3(0, 0.07, 0), iron)   # grouser bar
			links.append({"node": l, "x": x, "i": i})
		# Mud skirt over the top run: team enamel with a brass edge and rivets.
		Steam.box(root, Vector3(0.9, 0.14, TR_LEN + 1.0), Vector3(x, TR_Y + TR_R + 0.2, 0), enamel)
		Steam.box(root, Vector3(0.95, 0.06, TR_LEN + 1.05), Vector3(x, TR_Y + TR_R + 0.12, 0), brass)
		for k in 6:
			Steam.sphere(root, 0.05, Vector3(x + 0.46 * sx, TR_Y + TR_R + 0.2, lerpf(-2.2, 2.2, k / 5.0)), brass)
	# Hull between the treads.
	var hull_top := maxf(1.9, hip - 0.55)
	Steam.box(root, Vector3(2.5, hull_top - 0.5, 4.6), Vector3(0, 0.5 + (hull_top - 0.5) * 0.5, 0), iron)
	Steam.box(root, Vector3(2.6, 0.12, 4.7), Vector3(0, hull_top, 0), brass)
	# Sloped glacis + ram plough at the front (+Z).
	var gl := Steam.box(root, Vector3(2.4, 0.18, 1.4), Vector3(0, hull_top - 0.45, 2.55), enamel)
	gl.rotation.x = 0.7
	for k in 5:
		var tooth := Steam.box(root, Vector3(0.12, 0.9, 0.5), Vector3(lerpf(-1.1, 1.1, k / 4.0), 0.6, 2.75), iron)
		tooth.rotation.x = -0.5
	Steam.box(root, Vector3(2.6, 0.15, 0.25), Vector3(0, 0.95, 2.95), brass)
	# Head lamps.
	for sx in [-0.8, 0.8]:
		Steam.cyl(root, 0.18, 0.2, Vector3(sx, hull_top - 0.25, 2.55), brass, 10).rotation.x = PI * 0.5
		Steam.sphere(root, 0.13, Vector3(sx, hull_top - 0.25, 2.66), Steam.glow(Color(1.0, 0.82, 0.5), 5.0))
	# Boiler lying across the back, with a riveted firebox door and a tall smokestack.
	var boiler := Steam.cyl(root, 0.75, 2.3, Vector3(0, hull_top + 0.35, -1.75), copper, 18)
	boiler.rotation.z = PI * 0.5
	for k in 3:
		var bb := Steam.band(root, 0.77, Vector3(lerpf(-0.9, 0.9, k / 2.0), hull_top + 0.35, -1.75), brass, 0.08)
		bb.rotation.z = PI * 0.5
	Steam.box(root, Vector3(0.6, 0.45, 0.08), Vector3(0, hull_top + 0.2, -2.52), iron)
	Steam.box(root, Vector3(0.4, 0.22, 0.04), Vector3(0, hull_top + 0.2, -2.57), Steam.glow(Color(1.0, 0.5, 0.15), 4.0))
	Steam.chimney(root, Vector3(0.75, hull_top + 0.9, -1.9), 2.2, 0.26, 0.5)
	# Turret ring the torso sits on.
	Steam.cyl(root, 1.05, 0.5, Vector3(0, hull_top + 0.25, 0.1), iron, 20)
	Steam.band(root, 1.08, Vector3(0, hull_top + 0.48, 0.1), brass, 0.1)
	Steam.gear(root, Vector3(0, hull_top + 0.05, 1.2), Vector3(PI * 0.5, 0, 0), 0.35, brass, 10)
	_place_links()


func _place_links() -> void:
	var straight := TR_LEN
	for l in links:
		var s := fposmod(float(l.i) / LINKS * perim + _phase, perim)
		var pos := Vector3.ZERO
		var ang := 0.0
		if s < straight:
			# bottom run, front to back (moving backwards relative to the hull when driving forwards)
			pos = Vector3(l.x, TR_Y - TR_R, TR_LEN * 0.5 - s)
			ang = 0.0
		elif s < straight + PI * TR_R:
			var a := (s - straight) / TR_R
			pos = Vector3(l.x, TR_Y - cos(a) * TR_R, -TR_LEN * 0.5 - sin(a) * TR_R)
			ang = -a
		elif s < 2.0 * straight + PI * TR_R:
			pos = Vector3(l.x, TR_Y + TR_R, -TR_LEN * 0.5 + (s - straight - PI * TR_R))
			ang = PI
		else:
			var a := (s - 2.0 * straight - PI * TR_R) / TR_R
			pos = Vector3(l.x, TR_Y + cos(a) * TR_R, TR_LEN * 0.5 + sin(a) * TR_R)
			ang = PI - a
		var n: Node3D = l.node
		n.position = pos
		n.rotation = Vector3(ang, 0, 0)


# --- Gyro --------------------------------------------------------------------------------------

func _build_rockets(team: int, hip: float) -> void:
	var iron := Steam.iron(1.0)
	var brass := Steam.brass(1.0)
	var dark := Steam.metal(Color(0.05, 0.045, 0.04), 0.0, 0.9, 0.0, 0.4)
	for sx in [-1.0, 1.0]:
		var boot := Node3D.new()
		boot.position = Vector3(0.42 * sx, hip - 1.15, 0.15)
		root.add_child(boot)
		Steam.cyl(boot, 0.2, 0.55, Vector3(0, 0.15, 0), iron, 12, 0.25)
		Steam.band(boot, 0.24, Vector3(0, 0.4, 0), brass, 0.05)
		Steam.cyl(boot, 0.12, 0.18, Vector3(0, -0.18, 0), dark, 10, 0.45)
		var flame := Steam.sphere(boot, 0.16, Vector3(0, -0.32, 0), Steam.glow(Color(1.0, 0.55, 0.1), 8.0))
		flame.scale = Vector3(0.7, 1.4, 0.7)
		Steam.sphere(boot, 0.07, Vector3(0, -0.28, 0), Steam.glow(Color(1.0, 0.95, 0.7), 6.0))
		Steam.steam(boot, Vector3(0, -0.5, 0), 0.7, 0.28, Vector3(0, -1.6, 0))


func _build_gyro(team: int, hip: float) -> void:
	var brass := Steam.brass(1.0)
	var copper := Steam.copper()
	var iron := Steam.iron(1.0)
	var enamel := _enamel(team)
	var wood := Steam.wood()
	# Gondola under the torso: a lacquered teardrop with a brass keel and portholes.
	var g := Steam.sphere(root, 1.0, Vector3(0, hip - 0.55, 0), enamel)
	g.scale = Vector3(1.05, 0.75, 1.5)
	Steam.band(root, 1.07, Vector3(0, hip - 0.5, 0), brass, 0.09).scale = Vector3(1, 1, 1.43)
	var keel := Steam.box(root, Vector3(0.16, 0.3, 2.6), Vector3(0, hip - 1.25, 0), brass)
	keel.rotation.x = 0.05
	for k in 3:
		Steam.sphere(root, 0.13, Vector3(1.0, hip - 0.55, lerpf(-0.6, 0.6, k / 2.0)), Steam.glow(Color(1.0, 0.8, 0.45), 4.0))
		Steam.sphere(root, 0.13, Vector3(-1.0, hip - 0.55, lerpf(-0.6, 0.6, k / 2.0)), Steam.glow(Color(1.0, 0.8, 0.45), 4.0))
	# Outrigger struts and two ducted rotors.
	for sx in [-1.0, 1.0]:
		var strut := Steam.cyl(root, 0.09, 1.6, Vector3(1.35 * sx, hip - 0.35, 0), copper, 8)
		strut.rotation.z = PI * 0.5
		var pod := Node3D.new()
		pod.position = Vector3(2.35 * sx, hip - 0.35, 0)
		root.add_child(pod)
		# Open ring shroud (stacked bands) so the spinning blades show from above.
		for k in 4:
			Steam.band(pod, 0.95, Vector3(0, -0.21 + k * 0.14, 0), copper if k % 3 != 0 else brass, 0.09)
		for k in 4:
			var spoke := Steam.box(pod, Vector3(0.06, 0.06, 0.9), Vector3.ZERO, iron)
			spoke.rotation.y = TAU * k / 4.0 + PI * 0.25
			spoke.position = Vector3(sin(spoke.rotation.y), 0, cos(spoke.rotation.y)) * 0.48 + Vector3(0, -0.2, 0)
		var rotor := Node3D.new()
		pod.add_child(rotor)
		Steam.cyl(rotor, 0.16, 0.3, Vector3.ZERO, iron, 10)
		for k in 5:
			var bl := Steam.box(rotor, Vector3(0.18, 0.03, 0.82), Vector3.ZERO, wood)
			bl.position = Vector3(sin(TAU * k / 5.0), 0, cos(TAU * k / 5.0)) * 0.48
			bl.rotation.y = TAU * k / 5.0
			bl.rotate_object_local(Vector3.FORWARD, 0.35)
		rotors.append(rotor)
		# Steam downwash under each rotor.
		var dw := Steam.steam(pod, Vector3(0, -0.4, 0), 0.6, 0.35, Vector3(0, -2.5, 0))
		_downwash.append(dw)
	# Tail boom, fin and a little pusher prop.
	var boom := Steam.cyl(root, 0.1, 2.2, Vector3(0, hip - 0.3, -2.3), brass, 8)
	boom.rotation.x = PI * 0.5
	var fin := Steam.box(root, Vector3(0.08, 0.9, 0.7), Vector3(0, hip + 0.1, -3.3), enamel)
	fin.rotation.x = -0.25
	Steam.box(root, Vector3(1.3, 0.06, 0.5), Vector3(0, hip - 0.3, -3.25), enamel)
	var tp := Node3D.new()
	tp.position = Vector3(0, hip - 0.3, -3.6)
	root.add_child(tp)
	for k in 3:
		var bl := Steam.box(tp, Vector3(0.12, 0.6, 0.03), Vector3.ZERO, wood)
		bl.rotation.z = TAU * k / 3.0
	rotors.append(tp)
	# Warm glow under the gondola so it reads as hovering at dusk.
	var gl := OmniLight3D.new()
	gl.light_color = Color(1.0, 0.75, 0.45)
	gl.light_energy = 1.5
	gl.omni_range = 4.0
	gl.position = Vector3(0, hip - 1.6, 0)
	root.add_child(gl)


# --- Runtime -----------------------------------------------------------------------------------

func update(delta: float) -> void:
	if delta <= 0.0 or not is_instance_valid(model) or not model.is_inside_tree():
		return
	_t += delta
	var p := model.global_position
	var v := Vector3(p.x - _last.x, 0, p.z - _last.z) / delta
	_last = p
	_speed = lerpf(_speed, v.length(), 1.0 - exp(-delta * 10.0))
	match kind:
		"tracks":
			# Links travel at ground speed (model units); wheels spin to match. Idle = slow creep.
			var ms: float = maxf(0.01, model.scale.x)
			_phase += _speed / ms * delta
			_place_links()
			for w in wheels:
				(w as Node3D).rotate_object_local(Vector3.UP, _speed / ms * delta / 0.6)
			# Engine judder.
			root.position.y = sin(_t * 31.0) * 0.012 * (1.0 + _speed * 0.3)
		"gyro":
			var spin := 18.0 + _speed * 3.0
			for i in rotors.size():
				var r: Node3D = rotors[i]
				if i < 2:
					r.rotate_object_local(Vector3.UP, spin * delta * (1.0 if i == 0 else -1.0))
				else:
					r.rotate_object_local(Vector3.FORWARD, spin * 1.5 * delta)
			# Hover: lift the whole model and bob; bank into the direction of travel.
			model.position.y = 0.55 + sin(_t * 2.2) * 0.12
			var lean := clampf(_speed * 0.02, 0.0, 0.18)
			model.rotation.x = lerpf(model.rotation.x, lean, 1.0 - exp(-delta * 4.0))
