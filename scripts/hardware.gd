extends RefCounted
## Bolt-on hardware for shop upgrades. Each item family has its own device that grows with tier;
## devices mount on a bone of the mech and are assembled in with a quick "morph" animation:
## every piece flies in from a scattered, spun, shrunken state and snaps into place, followed by
## a flash. Used both on the in-world mechs and in the purchase popup.

const Steam = preload("res://scripts/steam.gd")
const D = preload("res://scripts/data.gd")

## family -> [bone, fallback bone, offset, euler]
const MOUNTS := {
	"plating":   ["Chest", "Chest", Vector3(0, -0.05, 0.95), Vector3.ZERO],
	"melee":     ["LowerArm.L", "Chest", Vector3(0.1, -0.3, 0.2), Vector3.ZERO],
	"ballistic": ["Chest", "Chest", Vector3(1.25, 0.25, 0.25), Vector3.ZERO],
	"energy":    ["Torso", "Torso", Vector3(0, 0.1, -0.95), Vector3.ZERO],
	"servo":     ["LowerLeg.L", "UpperLeg.L", Vector3(0.45, 0.2, 0.1), Vector3(0, 0, PI * 0.5)],
	"mobility":  ["Torso", "Torso", Vector3(0, -0.25, -0.85), Vector3.ZERO],
	"core":      ["Head", "Chest", Vector3(0, 0.75, -0.1), Vector3.ZERO],
	"mend":      ["Chest", "Torso", Vector3(0.2, 0.15, -0.85), Vector3.ZERO],
}


static func build(family: String, tier: int, team: int) -> Node3D:
	var root := Node3D.new()
	root.name = "HW_" + family
	var col: Color = D.TEAM_COLORS[team]
	var brass := Steam.brass(1.0)
	var copper := Steam.copper()
	var iron := Steam.iron(1.0)
	var glow := Steam.glow(col, 3.0)
	var t := clampi(tier, 1, 3)
	match family:
		"plating":
			# Layered riveted armour plates, one more layer per tier.
			for k in t:
				var w := 1.3 - k * 0.22
				Steam.box(root, Vector3(w, 0.9 - k * 0.15, 0.14), Vector3(0, 0, k * 0.13), iron if k % 2 == 0 else brass)
				for sx in [-1.0, 1.0]:
					Steam.sphere(root, 0.05, Vector3(sx * (w * 0.5 - 0.08), 0.3 - k * 0.07, k * 0.13 + 0.08), brass)
			if t >= 3:
				Steam.box(root, Vector3(0.3, 0.3, 0.06), Vector3(0, 0.1, 0.42), glow)
		"melee":
			# Piston-driven forearm blade / claws.
			Steam.cyl(root, 0.2, 0.9, Vector3.ZERO, copper, 10).rotation.x = PI * 0.5
			Steam.band(root, 0.22, Vector3(0, 0, -0.3), brass, 0.06).rotation.x = PI * 0.5
			Steam.cyl(root, 0.07, 0.6, Vector3(0.18, 0.12, 0.2), Steam.steel_mat(), 6).rotation.x = PI * 0.5
			for k in t:
				var bl := Steam.box(root, Vector3(0.05, 0.16, 1.0 + k * 0.25), Vector3((k - (t - 1) * 0.5) * 0.16, -0.05, 0.85 + k * 0.1), Steam.steel_mat())
				bl.rotation.x = 0.08
			if t >= 2:
				Steam.box(root, Vector3(0.05, 0.03, 1.1), Vector3(0, -0.15, 0.85), glow)
		"ballistic":
			# Shoulder gun pod: drum magazine + 1/2/3 barrels.
			Steam.box(root, Vector3(0.6, 0.55, 0.9), Vector3.ZERO, iron)
			var drum := Steam.cyl(root, 0.32, 0.25, Vector3(0.35, 0, -0.1), brass, 14)
			drum.rotation.z = PI * 0.5
			for k in t:
				var a := TAU * k / maxf(1.0, t)
				var off := Vector3(cos(a), sin(a), 0) * (0.0 if t == 1 else 0.13)
				var br := Steam.cyl(root, 0.07 + (0.03 if t == 1 else 0.0), 1.2 + t * 0.15, off + Vector3(0, 0.05, 0.85), Steam.steel_mat(), 8)
				br.rotation.x = PI * 0.5
			Steam.band(root, 0.22, Vector3(0, 0.05, 1.3), brass, 0.06).rotation.x = PI * 0.5
		"energy":
			# Capacitor bank: glass cells glowing team colour, coils on top.
			for k in t + 1:
				var x := (k - t * 0.5) * 0.34
				Steam.cyl(root, 0.13, 0.75, Vector3(x, 0, 0), glow, 10)
				Steam.cyl(root, 0.16, 0.08, Vector3(x, 0.4, 0), brass, 10)
				Steam.cyl(root, 0.16, 0.08, Vector3(x, -0.4, 0), brass, 10)
			Steam.box(root, Vector3(0.36 * (t + 1) + 0.1, 0.1, 0.4), Vector3(0, -0.47, 0), iron)
			if t >= 2:
				for k in 4:
					Steam.band(root, 0.12, Vector3(0, 0.55 + k * 0.08, 0), copper, 0.04)
		"servo":
			# Exposed gear train + hydraulic ram on the knee.
			var g1 := Steam.gear(root, Vector3.ZERO, Vector3.ZERO, 0.32, brass, 10)
			g1.name = "HWSpin"
			Steam.gear(root, Vector3(0.0, 0.0, 0.0) + Vector3(0.38, 0.0, 0.25), Vector3.ZERO, 0.2, copper, 8)
			if t >= 2:
				Steam.gear(root, Vector3(-0.3, 0.0, 0.32), Vector3.ZERO, 0.17, copper, 8)
			Steam.cyl(root, 0.07, 0.8, Vector3(0, 0.1, -0.4), Steam.steel_mat(), 6).rotation.x = 0.4
		"mobility":
			# Twin thruster nozzles (three at tier 2) with a flame.
			var n := 2 if t == 1 else 3
			for k in n:
				var x := (k - (n - 1) * 0.5) * 0.45
				Steam.cyl(root, 0.18, 0.6, Vector3(x, 0, 0), iron, 12, 0.13)
				Steam.cyl(root, 0.22, 0.12, Vector3(x, -0.35, 0), copper, 12, 0.28)
				var fl := Steam.cyl(root, 0.14, 0.5 + t * 0.15, Vector3(x, -0.7 - t * 0.07, 0), Steam.glow(Color(1.0, 0.6, 0.25), 6.0), 8, 0.0)
				fl.rotation.x = PI
			Steam.box(root, Vector3(0.45 * n + 0.1, 0.25, 0.3), Vector3(0, 0.35, 0), brass)
		"core":
			# Gyroscopic command module: glowing orb in spinning brass rings.
			Steam.cyl(root, 0.08, 0.35, Vector3(0, -0.2, 0), iron, 6)
			Steam.sphere(root, 0.18 + t * 0.03, Vector3(0, 0.18, 0), Steam.glow(col, 4.0))
			var rings := Node3D.new()
			rings.name = "HWSpin"
			rings.position = Vector3(0, 0.18, 0)
			root.add_child(rings)
			Steam.band(rings, 0.32, Vector3.ZERO, brass, 0.05)
			Steam.band(rings, 0.36, Vector3.ZERO, copper, 0.04).rotation.x = PI * 0.5
			if t >= 2:
				Steam.band(rings, 0.4, Vector3.ZERO, brass, 0.04).rotation.z = PI * 0.5
		"mend":
			Steam.box(root, Vector3(0.55, 0.7, 0.4), Vector3.ZERO, brass)
			for sx in [-1.0, 1.0]:
				var jar := Steam.cyl(root, 0.1, 0.55, Vector3(0.16 * sx, 0.15, 0.22), Steam.glow(Color(0.45, 0.95, 0.55), 2.0), 10)
				jar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			Steam.cyl(root, 0.04, 0.45, Vector3(0, 0.55, 0), copper, 6)
		_:
			# Consumables: a small brass toolbox.
			Steam.box(root, Vector3(0.6, 0.35, 0.35), Vector3.ZERO, brass)
			Steam.cyl(root, 0.04, 0.4, Vector3(0, 0.25, 0), iron, 6).rotation.z = PI * 0.5
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return root


## The morph: scatter every piece of `device`, then fly/spin/scale each one back into place with a
## staggered snap. Total ~0.9 s. `spread` is in the device's local units.
static func assemble(device: Node3D, spread: float = 1.6, duration: float = 0.55) -> float:
	var pieces: Array = []
	for c in device.get_children():
		if c is Node3D:
			pieces.append(c)
	var stagger := 0.35 / maxf(1.0, pieces.size())
	var i := 0
	for c in pieces:
		var n := c as Node3D
		var rest_pos := n.position
		var rest_rot := n.rotation
		var rest_scale := n.scale
		var dir := Vector3(randf_range(-1, 1), randf_range(-0.3, 1.0), randf_range(-1, 1)).normalized()
		n.position = rest_pos + dir * spread * randf_range(0.6, 1.0)
		n.rotation = rest_rot + Vector3(randf_range(-3, 3), randf_range(-3, 3), randf_range(-3, 3))
		n.scale = rest_scale * 0.05
		var tw := n.create_tween()
		tw.tween_interval(i * stagger)
		tw.set_parallel(true)
		tw.tween_property(n, "position", rest_pos, duration).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(n, "rotation", rest_rot, duration).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw.tween_property(n, "scale", rest_scale, duration * 0.8).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		i += 1
	# Brief brass-hot glow over the whole device while it settles.
	var flash := OmniLight3D.new()
	flash.light_color = Color(1.0, 0.75, 0.4)
	flash.light_energy = 0.0
	flash.omni_range = 3.0
	device.add_child(flash)
	var ft := flash.create_tween()
	ft.tween_property(flash, "light_energy", 6.0, 0.15)
	ft.tween_interval(pieces.size() * stagger + duration * 0.5)
	ft.tween_property(flash, "light_energy", 0.0, 0.35)
	ft.tween_callback(flash.queue_free)
	return pieces.size() * stagger + duration


static func mount_for(family: String, skeleton: Skeleton3D) -> Array:
	var m: Array = MOUNTS.get(family, MOUNTS["core"])
	var bone: String = m[0] if skeleton.find_bone(m[0]) >= 0 else m[1]
	return [bone, m[2], Basis.from_euler(m[3])]
