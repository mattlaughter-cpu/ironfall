extends RefCounted
## Bolt-on hardware for shop upgrades. Each item family has its own device that grows with tier;
## devices mount on a bone of the mech and are assembled in with a quick "morph" animation:
## every piece flies in from a scattered, spun, shrunken state and snaps into place, followed by
## a flash. Used both on the in-world mechs and in the purchase popup.
##
## A device's DIRECT children are its assembly pieces (sub-assemblies of many meshes). Static meshes
## inside each piece are merged per material after building, so a tier-3 device costs a handful of
## draw calls. Moving bits (pistons, gears, flames, arcs, needles) are driven by a small HWAnim node
## attached to the device; the node named "HWSpin" is spun by the owning hero (or by HWAnim when the
## device is shown outside a hero, e.g. in the purchase popup).

const Steam = preload("res://scripts/steam.gd")
const D = preload("res://scripts/data.gd")
const GLOW_SH := preload("res://shaders/hw_glow.gdshader")
const GLASS_SH := preload("res://shaders/hw_glass.gdshader")
const FLAME_SH := preload("res://shaders/hw_flame.gdshader")
const FLUID_SH := preload("res://shaders/hw_fluid.gdshader")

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
	"aux":       ["Chest", "Torso", Vector3(-1.2, 0.25, 0.15), Vector3.ZERO],
}

const HERO_SPIN := 6.0          # rad/s hero.gd spins "HWSpin" at
const FLUID_GREEN := Color(0.35, 1.0, 0.5)
const HEAT := Color(1.0, 0.5, 0.18)

static var _cache := {}
static var _anim: HWAnim


## Per-device animator: everything that moves except the hero-driven HWSpin.
class HWAnim extends Node:
	var spins: Array = []   # [node, local axis, rad/s]
	var osc: Array = []     # [node, rest pos, axis, amplitude, speed, phase]
	var wob: Array = []     # [node, rest rot, axis, amplitude, speed, phase]
	var flick: Array = []   # [node, rest scale, amount, speed, phase]
	var arcs: Array = []    # [mesh instance, a, b]
	var bolts: Array = []
	var hw_spin: Node3D = null
	var _own_spin := false
	var _t := 0.0
	var _arc_t := 0.0

	func _ready() -> void:
		var host := get_parent().get_parent() if get_parent() else null
		_own_spin = hw_spin != null and (host == null or not host.has_method("mount_hardware"))
		_t = randf() * 10.0

	func _process(delta: float) -> void:
		var dev := get_parent() as Node3D
		if dev == null or not dev.is_visible_in_tree():
			return
		_t += delta
		if _own_spin and is_instance_valid(hw_spin):
			hw_spin.rotate_object_local(Vector3.UP, HERO_SPIN * delta)
		for s in spins:
			var n: Node3D = s[0]
			n.rotate_object_local(s[1], float(s[2]) * delta)
		for o in osc:
			var n: Node3D = o[0]
			n.position = o[1] + o[2] * (float(o[3]) * sin(_t * float(o[4]) + float(o[5])))
		for w in wob:
			var n: Node3D = w[0]
			n.rotation = w[1] + w[2] * (float(w[3]) * sin(_t * float(w[4]) + float(w[5])))
		for f in flick:
			var n: Node3D = f[0]
			var ph := _t * float(f[3]) + float(f[4])
			var k := 1.0 + float(f[2]) * (sin(ph) * 0.6 + sin(ph * 2.7 + 1.3) * 0.4)
			var rs: Vector3 = f[1]
			n.scale = Vector3(rs.x * (0.92 + 0.08 * k), rs.y * k, rs.z * (0.92 + 0.08 * k))
		if arcs.is_empty():
			return
		_arc_t += delta
		if _arc_t < 0.06:
			return
		_arc_t = 0.0
		for a in arcs:
			var mi: MeshInstance3D = a[0]
			mi.visible = randf() < 0.55
			if not mi.visible:
				continue
			mi.mesh = bolts[randi() % bolts.size()]
			var p0: Vector3 = a[1]
			var p1: Vector3 = a[2] + Vector3(randf_range(-0.05, 0.05), randf_range(-0.05, 0.05), randf_range(-0.05, 0.05))
			var d := p1 - p0
			var up := Vector3.UP if absf(d.normalized().y) < 0.95 else Vector3.RIGHT
			mi.transform = Transform3D(Basis.looking_at(d.normalized(), up).scaled_local(Vector3(1, 1, d.length())), p0)


# ---------------------------------------------------------------------------------------------
# Build

static func build(family: String, tier: int, team: int, item_id: String = "") -> Node3D:
	var root := Node3D.new()
	root.name = "HW_" + family
	var col: Color = D.TEAM_COLORS[clampi(team, 0, D.TEAM_COLORS.size() - 1)]
	var t := clampi(tier, 1, 3)
	_anim = HWAnim.new()
	_anim.name = "HWAnim"
	match family:
		"plating":
			_plating(root, t, col)
		"melee":
			_melee(root, t, col)
		"ballistic":
			_ballistic(root, t, col)
		"energy":
			_energy(root, t, col)
		"servo":
			_servo(root, t, col)
		"mobility":
			_mobility(root, t, col)
		"core":
			_core(root, t, col)
		"mend":
			_mend(root, t, col)
		"aux":
			_aux(root, item_id, col)
		_:
			_supplies(root, col)
	for c in root.get_children():
		if c is Node3D:
			_bake(c)
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var a := _anim
	_anim = null
	if a.spins.size() + a.osc.size() + a.wob.size() + a.flick.size() + a.arcs.size() > 0 or a.hw_spin != null:
		root.add_child(a)
	else:
		a.free()
	return root


# --- Plating: riveted, bevelled armour on the chest front (+Z outward). ----------------------
static func _plating(root: Node3D, t: int, col: Color) -> void:
	var iron := Steam.iron()
	var brass := Steam.brass()
	var dark := _dark()
	var en := _enamel(col)
	var s := 1.0 + (t - 1) * 0.08
	# Main breastplate with brass trim rails and rivet rows.
	var g := _grp(root, "Breastplate")
	_cbox(g, Vector3(1.25, 0.95, 0.18) * Vector3(s, s, 1), Vector3.ZERO, iron, 0.06)
	for sy in [-1.0, 1.0]:
		_cbox(g, Vector3(1.32 * s, 0.13, 0.22), Vector3(0, sy * 0.47 * s, 0.03), brass, 0.04)
		_rivets(g, Vector3(-0.56 * s, sy * 0.47 * s, 0.15), Vector3(0.56 * s, sy * 0.47 * s, 0.15), 7, 0.032, brass)
	# Sloped collar plate: the part the top-down camera sees most.
	var collar := _grp(root, "Collar", Vector3(0, 0.6 * s, -0.08), Vector3(-0.45, 0, 0))
	_cbox(collar, Vector3(1.15 * s, 0.1, 0.45), Vector3.ZERO, iron, 0.04)
	_cbox(collar, Vector3(0.26, 0.11, 0.47), Vector3.ZERO, en, 0.03)
	_rivets(collar, Vector3(-0.48 * s, 0.06, 0.15), Vector3(0.48 * s, 0.06, 0.15), 6, 0.03, brass)
	# Team enamel stripe with a chevron.
	var st := _grp(root, "Stripe", Vector3(0, 0, 0.11 + (0.13 if t >= 2 else 0.0)))
	_cbox(st, Vector3(0.24, 0.9 * s, 0.06), Vector3.ZERO, en, 0.02)
	for k in 2:
		var ch := _cbox(st, Vector3(0.36, 0.07, 0.05), Vector3(0, -0.22 - k * 0.14, 0.025), brass, 0.015)
		ch.rotation.z = 0.0
		_cbox(st, Vector3(0.2, 0.06, 0.05), Vector3(-0.09, -0.19 - k * 0.14, 0.03), brass, 0.015).rotation.z = -0.6
		_cbox(st, Vector3(0.2, 0.06, 0.05), Vector3(0.09, -0.19 - k * 0.14, 0.03), brass, 0.015).rotation.z = 0.6
	if t >= 2:
		# Second (reactive) layer and angled cheek plates wrapping the flanks.
		var l2 := _grp(root, "Layer2", Vector3(0, -0.06, 0.15))
		_cbox(l2, Vector3(0.86 * s, 0.66 * s, 0.14), Vector3.ZERO, iron, 0.05)
		_cbox(l2, Vector3(0.9 * s, 0.07, 0.17), Vector3(0, 0.33 * s, 0.0), brass, 0.03)
		for sx in [-1.0, 1.0]:
			_rivets(l2, Vector3(sx * 0.36 * s, 0.25, 0.08), Vector3(sx * 0.36 * s, -0.3, 0.08), 4, 0.03, brass)
			var w := _grp(root, "Cheek", Vector3(sx * 0.8 * s, 0.05, -0.15), Vector3(0, sx * 0.6, 0))
			_cbox(w, Vector3(0.48, 0.9 * s, 0.15), Vector3.ZERO, iron, 0.05)
			_cbox(w, Vector3(0.08, 0.92 * s, 0.18), Vector3(sx * 0.22, 0, 0.01), brass, 0.03)
			_cbox(w, Vector3(0.1, 0.8 * s, 0.05), Vector3(-sx * 0.05, 0, 0.08), en, 0.02)
			_rivets(w, Vector3(sx * 0.22, 0.38, 0.1), Vector3(sx * 0.22, -0.38, 0.1), 4, 0.028, brass)
		_gauge(root, Vector3(0.42 * s, 0.22 * s, 0.25), Vector3(PI * 0.5, 0, 0), 0.12)
	if t >= 3:
		# Reactor grille glowing through the plate, a keel ridge, shoulder spikes and vent stacks.
		var gr := _grp(root, "Grille", Vector3(0, 0.12, 0.31))
		_cbox(gr, Vector3(0.5, 0.36, 0.08), Vector3.ZERO, dark, 0.02)
		_cbox(gr, Vector3(0.56, 0.42, 0.06), Vector3(0, 0, -0.02), Steam.brass(), 0.02)
		for k in 4:
			_cbox(gr, Vector3(0.42, 0.045, 0.06), Vector3(0, -0.12 + k * 0.08, 0.02), _glow(col, 4.0, 0.35, 2.4), 0.01)
		var keel := _grp(root, "Keel", Vector3(0, -0.28, 0.33))
		_mi(keel, _blade_mesh(0.07, 0.16, 0.5), Vector3(0, 0.1, 0), Steam.steel_mat(), Vector3(PI * 0.5, 0, 0))
		for sx in [-1.0, 1.0]:
			var sp := _grp(root, "Spike", Vector3(sx * 0.66 * s, 0.56 * s, -0.02), Vector3(0, 0, -sx * 0.5))
			_cyl(sp, 0.11, 0.1, Vector3.ZERO, Steam.brass(), Vector3.ZERO, 10)
			_cyl(sp, 0.09, 0.42, Vector3(0, 0.25, 0), Steam.steel_mat(), Vector3.ZERO, 8, 0.0)
			var vent := _grp(root, "Stack", Vector3(sx * 0.3, 0.62 * s, -0.28))
			_cyl(vent, 0.07, 0.36, Vector3(0, 0.1, 0), Steam.copper(), Vector3.ZERO, 10)
			_cyl(vent, 0.095, 0.06, Vector3(0, 0.3, 0), Steam.brass(), Vector3.ZERO, 10)
			_cyl(vent, 0.06, 0.02, Vector3(0, 0.335, 0), _glow(HEAT, 4.0, 0.4, 3.0), Vector3.ZERO, 10)


# --- Melee: forearm weapon, +Z forward along the arm. ----------------------------------------
static func _melee(root: Node3D, t: int, col: Color) -> void:
	var iron := Steam.iron()
	var brass := Steam.brass()
	var steel := Steam.steel_mat()
	var en := _enamel(col)
	var g := _grp(root, "Housing")
	_cyl(g, 0.21, 0.85, Vector3.ZERO, iron, Vector3(PI * 0.5, 0, 0), 12)
	for z in [-0.36, 0.0, 0.36]:
		_cyl(g, 0.235, 0.08, Vector3(0, 0, z), brass, Vector3(PI * 0.5, 0, 0), 12)
	_cbox(g, Vector3(0.14, 0.08, 0.62), Vector3(0, 0.21, 0), en, 0.025)
	_rivets(g, Vector3(0, 0.255, -0.26), Vector3(0, 0.255, 0.26), 4, 0.03, brass)
	# Side rams that pump while idle.
	var pist := _grp(root, "Pistons")
	for sx in [-1.0, 1.0]:
		_cyl(pist, 0.07, 0.5, Vector3(sx * 0.25, 0.05, -0.05), iron, Vector3(PI * 0.5, 0, 0), 8)
		_cyl(pist, 0.085, 0.06, Vector3(sx * 0.25, 0.05, -0.3), brass, Vector3(PI * 0.5, 0, 0), 8)
		var rod := _cyl(pist, 0.04, 0.4, Vector3(sx * 0.25, 0.05, 0.3), steel, Vector3(PI * 0.5, 0, 0), 8)
		_osc(rod, Vector3(0, 0, 1), 0.06, 5.0, 0.0 if sx < 0 else PI)
	match t:
		1:
			# Hydraulic fist: an armoured knuckle block with brass knuckle studs.
			var f := _grp(root, "Fist", Vector3(0, 0, 0.62))
			_cbox(f, Vector3(0.5, 0.44, 0.36), Vector3.ZERO, iron, 0.06)
			_cbox(f, Vector3(0.52, 0.1, 0.38), Vector3(0, 0.2, 0), brass, 0.03)
			for k in 3:
				_cyl(f, 0.075, 0.14, Vector3((k - 1) * 0.15, 0.02, 0.22), brass, Vector3(PI * 0.5, 0, 0), 10)
				_cyl(f, 0.05, 0.03, Vector3((k - 1) * 0.15, 0.02, 0.3), steel, Vector3(PI * 0.5, 0, 0), 10)
		2:
			# Mono-edge blades: twin long blades with glowing edges off a brass guard.
			var gd := _grp(root, "Guard", Vector3(0, 0, 0.47))
			_cbox(gd, Vector3(0.6, 0.16, 0.14), Vector3.ZERO, brass, 0.04)
			_cbox(gd, Vector3(0.3, 0.3, 0.12), Vector3(0, 0, -0.04), iron, 0.04)
			for sx in [-1.0, 1.0]:
				var b := _grp(root, "Blade", Vector3(sx * 0.14, -0.02, 0.5), Vector3(0, sx * 0.05, 0))
				_mi(b, _blade_mesh(0.05, 0.22, 1.35), Vector3.ZERO, steel)
				_mi(b, _blade_mesh(0.02, 0.05, 1.3), Vector3(0, -0.1, 0.02), _glow(col, 5.0, 0.25, 3.0))
		_:
			# Breaker claws: three hooked claws, glowing inner edges, flexing slowly.
			var hk := _grp(root, "Knuckle", Vector3(0, 0, 0.52))
			_cbox(hk, Vector3(0.62, 0.42, 0.3), Vector3.ZERO, iron, 0.06)
			_cbox(hk, Vector3(0.64, 0.1, 0.32), Vector3(0, 0.2, 0), brass, 0.03)
			for k in 3:
				_cbox(hk, Vector3(0.12, 0.05, 0.05), Vector3((k - 1) * 0.18, 0.0, 0.16), _glow(col, 4.0, 0.35, 2.5), 0.01)
			for sx in [-1.0, 1.0]:
				var stk := _cyl(hk, 0.06, 0.32, Vector3(sx * 0.2, 0.32, -0.08), Steam.copper(), Vector3.ZERO, 10)
				stk.name = "Stack"
				_cyl(hk, 0.05, 0.02, Vector3(sx * 0.2, 0.485, -0.08), _glow(HEAT, 4.0, 0.4, 3.5), Vector3.ZERO, 10)
			var claws := _grp(root, "Claws", Vector3(0, 0.02, 0.62))
			var flex := Node3D.new()
			flex.set_meta("dyn", true)
			claws.add_child(flex)
			for k in 3:
				var x := (k - 1) * 0.2
				_mi(flex, _claw_mesh(1.2, 0.2), Vector3(x, 0, 0), steel, Vector3(0, (k - 1) * -0.12, 0))
				_mi(flex, _claw_mesh(1.1, 0.07), Vector3(x, -0.09, 0.03), _glow(col, 5.0, 0.3, 3.0), Vector3(0, (k - 1) * -0.12, 0))
			_wob(flex, Vector3(1, 0, 0), 0.08, 2.2, 0.0)


# --- Ballistic: shoulder gun pod, barrel along +Z. -------------------------------------------
static func _ballistic(root: Node3D, t: int, col: Color) -> void:
	var iron := Steam.iron()
	var brass := Steam.brass()
	var steel := Steam.steel_mat()
	var dark := _dark()
	var en := _enamel(col)
	var len := 0.95 + (t - 1) * 0.1
	var rc := _grp(root, "Receiver")
	_cbox(rc, Vector3(0.56, 0.5, len), Vector3.ZERO, iron, 0.07)
	_cbox(rc, Vector3(0.05, 0.3, len * 0.65), Vector3(0.29, 0, 0), en, 0.02)
	_cbox(rc, Vector3(0.05, 0.3, len * 0.65), Vector3(-0.29, 0, 0), en, 0.02)
	_rivets(rc, Vector3(0.31, 0.19, -len * 0.4), Vector3(0.31, 0.19, len * 0.4), 5, 0.028, brass)
	_cbox(rc, Vector3(0.3, 0.3, 0.32), Vector3(-0.32, -0.12, -0.12), brass, 0.05)
	# Cooling fins on top (read from the high camera).
	var fins := _grp(root, "Fins", Vector3(0, 0.3, -0.05))
	for k in 5:
		_cbox(fins, Vector3(0.035, 0.15, len * 0.7), Vector3((k - 2) * 0.1, 0, 0), brass if k % 2 == 0 else Steam.copper(), 0.012)
	# Ammo box + belt of brass cartridges feeding the receiver.
	var am := _grp(root, "Ammo", Vector3(0.45, -0.1, -0.15))
	if t >= 3:
		_cyl(am, 0.36, 0.3, Vector3(0.06, 0, 0), brass, Vector3(0, 0, PI * 0.5), 18)
		_cyl(am, 0.38, 0.06, Vector3(0.2, 0, 0), iron, Vector3(0, 0, PI * 0.5), 18)
		_cyl(am, 0.12, 0.08, Vector3(0.24, 0, 0), en, Vector3(0, 0, PI * 0.5), 12)
	else:
		_cbox(am, Vector3(0.28, 0.4, 0.46), Vector3(0.04, 0, 0), Steam.metal(Color(0.24, 0.27, 0.18), 0.0, 0.6), 0.04)
		_cbox(am, Vector3(0.3, 0.06, 0.48), Vector3(0.04, 0.12, 0), brass, 0.02)
	for k in 6:
		var a := float(k) / 5.0
		var p := Vector3(0.02 - a * 0.18, 0.26 + sin(a * PI) * 0.1, 0.08 - a * 0.04)
		_cyl(am, 0.035, 0.16, p, brass, Vector3(PI * 0.5, 0, 0), 6)
	match t:
		1:
			var b := _grp(root, "Barrel", Vector3(0, 0.03, len * 0.5))
			_cyl(b, 0.09, 1.1, Vector3(0, 0, 0.5), steel, Vector3(PI * 0.5, 0, 0), 10)
			_cyl(b, 0.14, 0.55, Vector3(0, 0, 0.28), dark, Vector3(PI * 0.5, 0, 0), 10)
			for k in 4:
				_cyl(b, 0.155, 0.05, Vector3(0, 0, 0.06 + k * 0.15), brass, Vector3(PI * 0.5, 0, 0), 10)
			_cbox(b, Vector3(0.3, 0.18, 0.24), Vector3(0, 0, 1.08), iron, 0.04)
			_cbox(b, Vector3(0.32, 0.04, 0.06), Vector3(0, 0, 1.06), dark, 0.01)
			_cyl(b, 0.05, 0.02, Vector3(0, 0, 1.205), _glow(HEAT, 3.0, 0.3, 2.0), Vector3(PI * 0.5, 0, 0), 10)
		2:
			# Gauss rifle: twin rails, glowing coil rings and a charge line between them.
			var b := _grp(root, "Rails", Vector3(0, 0.03, len * 0.5))
			for sx in [-1.0, 1.0]:
				_cbox(b, Vector3(0.08, 0.14, 1.55), Vector3(sx * 0.12, 0, 0.72), steel, 0.025)
			_cbox(b, Vector3(0.03, 0.03, 1.45), Vector3(0, 0, 0.75), _glow(col, 6.0, 0.45, 5.0), 0.01)
			for k in 5:
				var z := 0.15 + k * 0.3
				_torus(b, 0.2, 0.06, Vector3(0, 0, z), Steam.copper(), Vector3(PI * 0.5, 0, 0))
				_torus(b, 0.2, 0.025, Vector3(0, 0, z + 0.04), _glow(col, 4.0, 0.4, 4.0), Vector3(PI * 0.5, 0, 0))
			_cbox(b, Vector3(0.38, 0.22, 0.16), Vector3(0, 0, 1.5), iron, 0.04)
			var cap := _grp(root, "Capacitor", Vector3(0, 0.0, -len * 0.5 - 0.12))
			_cyl(cap, 0.17, 0.3, Vector3.ZERO, _glow(col, 3.0, 0.5, 3.0), Vector3(PI * 0.5, 0, 0), 12)
			_cyl(cap, 0.2, 0.06, Vector3(0, 0, -0.15), brass, Vector3(PI * 0.5, 0, 0), 12)
		_:
			# Siege rotary: six spinning barrels inside glowing accelerator rings, heat-glow muzzles.
			var b := _grp(root, "Rotary", Vector3(0, 0.03, len * 0.5))
			var spin := Node3D.new()
			spin.name = "HWSpin"
			spin.set_meta("dyn", true)
			spin.position = Vector3(0, 0, 0.75)
			spin.rotation.x = PI * 0.5
			b.add_child(spin)
			_anim.hw_spin = spin
			for k in 6:
				var a := TAU * k / 6.0
				_cyl(spin, 0.05, 1.5, Vector3(cos(a), 0, sin(a)) * 0.13, steel, Vector3.ZERO, 8)
				_cyl(spin, 0.035, 0.02, Vector3(cos(a) * 0.13, 0.76, sin(a) * 0.13), _glow(HEAT, 5.0, 0.3, 6.0), Vector3.ZERO, 8)
			for y in [-0.6, 0.05, 0.7]:
				_cyl(spin, 0.22, 0.06, Vector3(0, y, 0), iron, Vector3.ZERO, 12)
			_cbox(spin, Vector3(0.04, 1.3, 0.3), Vector3.ZERO, brass, 0.01)
			for k in 3:
				var z := 0.25 + k * 0.4
				_torus(b, 0.27, 0.07, Vector3(0, 0, z), Steam.copper(), Vector3(PI * 0.5, 0, 0))
				_torus(b, 0.27, 0.03, Vector3(0, 0, z + 0.05), _glow(col, 4.5, 0.4, 4.0), Vector3(PI * 0.5, 0, 0))
			_torus(b, 0.25, 0.05, Vector3(0, 0, 1.5), _glow(HEAT, 3.5, 0.3, 2.0), Vector3(PI * 0.5, 0, 0))
			var bp := _grp(root, "Breech", Vector3(0, 0.03, -len * 0.5 - 0.1))
			_cyl(bp, 0.26, 0.22, Vector3.ZERO, brass, Vector3(PI * 0.5, 0, 0), 14)
			_cyl(bp, 0.1, 0.05, Vector3(0, 0, -0.13), _glow(col, 3.0, 0.5, 3.0), Vector3(PI * 0.5, 0, 0), 12)
			_gauge(root, Vector3(0, 0.33, -len * 0.32), Vector3(-0.3, 0, 0), 0.1)


# --- Energy: capacitor bank on the back (-Z outward). ----------------------------------------
static func _energy(root: Node3D, t: int, col: Color) -> void:
	var iron := Steam.iron()
	var brass := Steam.brass()
	var copper := Steam.copper()
	var n := t + 1
	var gap := 0.34
	var w := gap * n + 0.12
	var fr := _grp(root, "Frame")
	_cbox(fr, Vector3(w, 1.05, 0.07), Vector3(0, 0, 0.2), iron, 0.03)
	_cbox(fr, Vector3(w, 0.13, 0.46), Vector3(0, -0.5, 0), iron, 0.04)
	_cbox(fr, Vector3(w, 0.11, 0.46), Vector3(0, 0.5, 0), brass, 0.04)
	_cbox(fr, Vector3(w * 0.5, 0.06, 0.1), Vector3(0, -0.45, -0.24), _enamel(col), 0.02)
	_rivets(fr, Vector3(-w * 0.45, 0.5, -0.24), Vector3(w * 0.45, 0.5, -0.24), n + 2, 0.03, brass)
	var glow := _glow(col, 4.5, 0.3, 2.5)
	var tops: Array = []
	for k in n:
		var x := (k - (n - 1) * 0.5) * gap
		var z := -0.02 - (0.14 if t >= 3 and (k == 0 or k == n - 1) else 0.0) * -1.0
		var tb := _grp(root, "Cell", Vector3(x, 0, z))
		_cyl(tb, 0.05, 0.84, Vector3.ZERO, glow, Vector3.ZERO, 8)
		for c in 5:
			_torus(tb, 0.085, 0.025, Vector3(0, -0.3 + c * 0.15, 0), glow, Vector3.ZERO)
		_cyl(tb, 0.14, 0.86, Vector3.ZERO, _glass(col), Vector3.ZERO, 14)
		for sy in [-1.0, 1.0]:
			_cyl(tb, 0.17, 0.09, Vector3(0, sy * 0.43, 0), brass, Vector3.ZERO, 14)
		_cyl(tb, 0.04, 0.12, Vector3(0, 0.55, 0), copper, Vector3.ZERO, 8)
		_sph(tb, 0.075, Vector3(0, 0.64, 0), _glow(col, 6.0, 0.5, 4.0))
		tops.append(Vector3(x, 0.64, z))
	if t >= 2:
		var tc := _grp(root, "TeslaCoil", Vector3(0, 0.56, 0.12))
		_cyl(tc, 0.06, 0.3, Vector3(0, 0.15, 0), iron, Vector3.ZERO, 8)
		for k in 3:
			_torus(tc, 0.12 - k * 0.025, 0.05, Vector3(0, 0.1 + k * 0.08, 0), copper, Vector3.ZERO)
		_torus(tc, 0.16, 0.07, Vector3(0, 0.36, 0), brass, Vector3.ZERO)
		_sph(tc, 0.07, Vector3(0, 0.4, 0), _glow(col, 6.0, 0.5, 6.0))
		_gauge(root, Vector3(w * 0.5 - 0.1, -0.32, -0.25), Vector3(-PI * 0.5, 0, 0), 0.09)
		var hs := _grp(root, "Leads")
		for k in n:
			var x := (k - (n - 1) * 0.5) * gap
			_hose(hs, [Vector3(x, -0.43, -0.05), Vector3(x, -0.6, -0.05), Vector3(x * 0.4, -0.62, 0.15), Vector3(x * 0.3, -0.4, 0.18)], 0.025, copper)
	if t >= 3:
		# Fusion overcore: a star in a glass bottle, caged by spinning brass rings, arcing to the cells.
		var fc := _grp(root, "Overcore", Vector3(0, 0.05, -0.42))
		_cyl(fc, 0.12, 0.2, Vector3(0, -0.32, 0.12), iron, Vector3(PI * 0.5, 0, 0), 8)
		_sph(fc, 0.17, Vector3.ZERO, _glow(col.lerp(Color.WHITE, 0.35), 6.0, 0.4, 3.0))
		_sph(fc, 0.27, Vector3.ZERO, _glass(col))
		var cage := Node3D.new()
		cage.name = "HWSpin"
		cage.set_meta("dyn", true)
		fc.add_child(cage)
		_anim.hw_spin = cage
		_torus(cage, 0.36, 0.04, Vector3.ZERO, brass, Vector3(PI * 0.5, 0, 0))
		var r2 := _torus(cage, 0.4, 0.035, Vector3.ZERO, copper, Vector3(0, 0, 0.6))
		r2.set_meta("dyn", true)
		_spin(r2, Vector3(1, 0, 0), 2.5)
		_torus(fc, 0.33, 0.05, Vector3(0, -0.04, 0), brass, Vector3.ZERO)
		_arcs(root, Vector3(0, 0.05, -0.42), tops, col)


# --- Servo: knee gear train; local Y is the gear axle (sideways once mounted). ---------------
static func _servo(root: Node3D, t: int, col: Color) -> void:
	var iron := Steam.iron()
	var brass := Steam.brass()
	var copper := Steam.copper()
	var steel := Steam.steel_mat()
	var r1 := 0.3 + (t - 1) * 0.06
	var bp := _grp(root, "Backplate", Vector3(0, 0.12, 0))
	_cbox(bp, Vector3(0.7 + t * 0.1, 0.07, 0.95 + t * 0.12), Vector3(0, 0, 0.05), iron, 0.03)
	_rivets(bp, Vector3(0.38, -0.05, -0.4), Vector3(0.38, -0.05, 0.5), 5, 0.03, brass)
	_rivets(bp, Vector3(-0.38, -0.05, -0.4), Vector3(-0.38, -0.05, 0.5), 5, 0.03, brass)
	var gt := _grp(root, "Gears")
	var g1 := Steam.gear(gt, Vector3.ZERO, Vector3.ZERO, r1, brass, 12)
	g1.name = "HWSpin"
	g1.set_meta("dyn", true)
	_anim.hw_spin = g1
	_cyl(g1, r1 * 0.3, 0.12, Vector3(0, -0.02, 0), _glow(col, 3.5, 0.35, 2.5) if t >= 2 else copper, Vector3.ZERO, 12)
	var gears := [[Vector3(0.05, 0.02, r1 * 1.1 + 0.24), 0.2, copper]]
	if t >= 2:
		gears.append([Vector3(-0.38, 0.02, -0.22), 0.17, copper])
	if t >= 3:
		gears.append([Vector3(0.3, 0.02, -0.38), 0.15, brass])
		gears.append([Vector3(0.36, 0.02, 0.62), 0.13, brass])
	for gd in gears:
		var r: float = gd[1]
		var gg := Steam.gear(gt, gd[0], Vector3.ZERO, r, gd[2], 8 if r < 0.18 else 10)
		gg.set_meta("dyn", true)
		gg.rotation.y = randf() * TAU
		_spin(gg, Vector3.UP, -HERO_SPIN * r1 / r)
	# Hydraulic rams along the shin.
	var rams := _grp(root, "Rams")
	for k in (1 if t == 1 else 2):
		var x := 0.32 if k == 0 else -0.32
		_cyl(rams, 0.075, 0.5, Vector3(x, -0.08, -0.5), iron, Vector3(PI * 0.5, 0, 0), 10)
		_cyl(rams, 0.09, 0.06, Vector3(x, -0.08, -0.74), brass, Vector3(PI * 0.5, 0, 0), 10)
		var rod := _cyl(rams, 0.04, 0.45, Vector3(x, -0.08, -0.12), steel, Vector3(PI * 0.5, 0, 0), 8)
		_osc(rod, Vector3(0, 0, 1), 0.07, 4.0, k * PI)
	if t >= 2:
		var cv := _grp(root, "Cover", Vector3(0, -0.1, -0.52))
		_cbox(cv, Vector3(0.5, 0.05, 0.3), Vector3.ZERO, _enamel(col), 0.02)
		_gauge(root, Vector3(-0.3, -0.12, 0.55), Vector3(PI, 0, 0), 0.1)
	if t >= 3:
		# Wound mainspring and an outer heat-glow ring round the flywheel.
		var ms := _grp(root, "Mainspring", Vector3(-0.42, -0.02, 0.48))
		for k in 3:
			_torus(ms, 0.07 + k * 0.055, 0.03, Vector3.ZERO, brass if k % 2 == 0 else steel, Vector3.ZERO)
		_cyl(ms, 0.04, 0.1, Vector3.ZERO, iron, Vector3.ZERO, 8)
		var ring := _grp(root, "Ring")
		_torus(ring, r1 * 1.35, 0.035, Vector3(0, 0.06, 0), _glow(col, 4.0, 0.4, 3.0), Vector3.ZERO)


# --- Mobility: thruster pack on the lower back, exhaust down and back. ------------------------
static func _mobility(root: Node3D, t: int, col: Color) -> void:
	var iron := Steam.iron()
	var brass := Steam.brass()
	var copper := Steam.copper()
	var n := 2 if t != 2 else 3
	var gap := 0.46 if t < 3 else 0.68
	var w := gap * n + 0.1
	var mf := _grp(root, "Manifold")
	_cbox(mf, Vector3(w, 0.26, 0.34), Vector3(0, 0.36, 0.02), brass, 0.06)
	_cbox(mf, Vector3(w * 0.9, 0.7, 0.08), Vector3(0, 0.05, 0.2), iron, 0.03)
	_cbox(mf, Vector3(w * 0.5, 0.07, 0.36), Vector3(0, 0.5, 0.02), _enamel(col), 0.02)
	_rivets(mf, Vector3(-w * 0.45, 0.36, -0.16), Vector3(w * 0.45, 0.36, -0.16), n + 3, 0.03, iron)
	if t < 3:
		for sx in [-1.0, 1.0] if n == 2 else [0.0]:
			var tk := _grp(root, "Tank", Vector3(sx * 0.0, 0.05, -0.05))
			_cyl(tk, 0.11, 0.55, Vector3.ZERO, copper, Vector3.ZERO, 12)
			_sph(tk, 0.11, Vector3(0, 0.28, 0), copper)
			for y in [-0.15, 0.12]:
				_cyl(tk, 0.125, 0.04, Vector3(0, y, 0), brass, Vector3.ZERO, 12)
			break
	var flame_col := HEAT if t < 3 else col.lerp(Color.WHITE, 0.25)
	for k in n:
		var x := (k - (n - 1) * 0.5) * gap
		var nz := _grp(root, "Nozzle", Vector3(x, 0, -0.08), Vector3(0.45, 0, 0))
		var rr := 0.17 if t < 3 else 0.26
		_cyl(nz, rr, 0.55, Vector3.ZERO, iron, Vector3.ZERO, 14)
		_cyl(nz, rr + 0.025, 0.06, Vector3(0, 0.15, 0), brass, Vector3.ZERO, 14)
		_cyl(nz, rr * 1.45, 0.3, Vector3(0, -0.4, 0), copper, Vector3.ZERO, 16, rr * 0.9)
		_torus(nz, rr * 1.3, 0.045, Vector3(0, -0.54, 0), _glow(HEAT, 4.0, 0.35, 5.0), Vector3.ZERO)
		var fl := Node3D.new()
		fl.set_meta("dyn", true)
		fl.position = Vector3(0, -0.55, 0)
		nz.add_child(fl)
		var flen := 0.65 + t * 0.2
		var outer := _mi(fl, _cone_mesh(), Vector3(0, -flen * 0.5, 0), _flame(flame_col), Vector3.ZERO, Vector3(rr * 2.2, flen, rr * 2.2))
		outer.set_meta("dyn", true)
		_flick(outer, 0.12, 13.0 + k)
		var inner := _mi(fl, _cone_mesh(), Vector3(0, -flen * 0.3, 0), _flame(Color(1.0, 0.9, 0.7)), Vector3.ZERO, Vector3(rr * 1.1, flen * 0.6, rr * 1.1))
		inner.set_meta("dyn", true)
		_flick(inner, 0.18, 17.0 + k)
		if t >= 3:
			# Aether turbine: an intake fan on top of each pod, visible from the camera.
			_torus(nz, rr + 0.02, 0.06, Vector3(0, 0.29, 0), brass, Vector3.ZERO)
			var fan := Node3D.new()
			fan.set_meta("dyn", true)
			fan.position = Vector3(0, 0.27, 0)
			nz.add_child(fan)
			for b in 6:
				var bl := _cbox(fan, Vector3(0.05, 0.02, rr * 0.9), Vector3(0, 0, rr * 0.45), Steam.steel_mat(), 0.008)
				var hold := Node3D.new()
				fan.add_child(hold)
				bl.reparent(hold, false)
				hold.rotation = Vector3(0, TAU * b / 6.0, 0)
				bl.rotation.z = 0.5
			_cyl(fan, 0.06, 0.05, Vector3(0, 0.01, 0), _glow(col, 4.0, 0.4, 3.0), Vector3.ZERO, 10)
			if k == 0:
				fan.name = "HWSpin"
				_anim.hw_spin = fan
			else:
				_spin(fan, Vector3.UP, -HERO_SPIN)
	if t >= 2:
		for sx in [-1.0, 1.0]:
			var fin := _grp(root, "Vane", Vector3(sx * (w * 0.5 + 0.1), 0.2, 0.0), Vector3(0, 0, sx * -0.35))
			_cbox(fin, Vector3(0.36, 0.05, 0.42), Vector3(sx * 0.12, 0, 0), iron, 0.02)
			_cbox(fin, Vector3(0.3, 0.055, 0.12), Vector3(sx * 0.14, 0, -0.12), _enamel(col), 0.015)
			_cyl(fin, 0.04, 0.03, Vector3(sx * 0.26, 0.04, 0.12), _glow(col, 5.0, 0.6, 7.0), Vector3.ZERO, 8)
		_gauge(root, Vector3(0, 0.36, -0.2), Vector3(-PI * 0.5, 0, 0), 0.09)


# --- Core: command module on the head. ---------------------------------------------------------
static func _core(root: Node3D, t: int, col: Color) -> void:
	var iron := Steam.iron()
	var brass := Steam.brass()
	var copper := Steam.copper()
	var orb_r := 0.17 + t * 0.03
	var cy := 0.22 + t * 0.02
	var base := _grp(root, "Base")
	_cyl(base, 0.08, 0.3, Vector3(0, -0.12, 0), iron, Vector3.ZERO, 8)
	_cyl(base, 0.24, 0.08, Vector3(0, 0.0, 0), brass, Vector3.ZERO, 16, 0.2)
	_cyl(base, 0.12, 0.08, Vector3(0, 0.07, 0), copper, Vector3.ZERO, 12, 0.08)
	for k in 6:
		var a := TAU * k / 6.0
		var fin := _cbox(base, Vector3(0.03, 0.14, 0.12), Vector3(cos(a) * 0.19, -0.06, sin(a) * 0.19), brass, 0.01)
		fin.rotation.y = -a + PI * 0.5
	var orb := _grp(root, "Orb", Vector3(0, cy, 0))
	_sph(orb, orb_r * 0.62, Vector3.ZERO, _glow(col.lerp(Color.WHITE, 0.3), 6.0, 0.35, 2.5))
	_sph(orb, orb_r, Vector3.ZERO, _glass(col))
	if t == 1:
		# Coolant loop: copper coil wrapped round the orb.
		var coil := _grp(root, "Coil", Vector3(0, cy, 0))
		_torus(coil, orb_r + 0.04, 0.035, Vector3(0, 0.06, 0), copper, Vector3(0.35, 0, 0))
		_torus(coil, orb_r + 0.04, 0.035, Vector3(0, -0.06, 0), copper, Vector3(-0.35, 0, 0))
		_hose(coil, [Vector3(orb_r + 0.04, 0, 0), Vector3(0.3, -0.05, 0), Vector3(0.24, -0.2, 0), Vector3(0.12, -0.2, 0)], 0.025, copper)
		return
	var gy := _grp(root, "Gyro", Vector3(0, cy, 0))
	var spin := Node3D.new()
	spin.name = "HWSpin"
	spin.set_meta("dyn", true)
	gy.add_child(spin)
	_anim.hw_spin = spin
	var rr := orb_r + 0.12
	_torus(spin, rr, 0.045, Vector3.ZERO, brass, Vector3.ZERO)
	var inner := Node3D.new()
	inner.set_meta("dyn", true)
	inner.rotation.x = PI * 0.5
	spin.add_child(inner)
	_torus(inner, rr - 0.05, 0.04, Vector3.ZERO, copper, Vector3.ZERO)
	_spin(inner, Vector3.UP, 3.0)
	if t >= 3:
		var inner2 := Node3D.new()
		inner2.set_meta("dyn", true)
		inner2.rotation.z = PI * 0.5
		spin.add_child(inner2)
		_torus(inner2, rr - 0.1, 0.035, Vector3.ZERO, brass, Vector3.ZERO)
		_spin(inner2, Vector3.UP, -4.5)
		for k in 12:
			var a := TAU * k / 12.0
			_cbox(spin, Vector3(0.04, 0.07, 0.04), Vector3(cos(a), 0, sin(a)) * rr, brass, 0.01)
		for k in 3:
			var a := TAU * k / 3.0
			_sph(spin, 0.045, Vector3(cos(a), 0, sin(a)) * (rr + 0.12), _glow(col, 6.0, 0.4, 4.0))
	# Antenna mast with a blinking beacon.
	var mast := _grp(root, "Mast", Vector3(-0.2, 0.05, -0.12))
	_cyl(mast, 0.025, 0.55 + t * 0.06, Vector3(0, 0.27, 0), Steam.steel_mat(), Vector3.ZERO, 6)
	_cyl(mast, 0.045, 0.06, Vector3(0, 0.08, 0), brass, Vector3.ZERO, 8)
	_sph(mast, 0.05, Vector3(0, 0.57 + t * 0.06, 0), _glow(Color(1.0, 0.25, 0.15) if t < 3 else col, 6.0, 0.9, 6.0))
	if t >= 3:
		# Difference engine: three stacked cog columns turning round the base.
		for k in 3:
			var a := TAU * k / 3.0 + 0.5
			var c := _grp(root, "Column", Vector3(cos(a) * 0.34, -0.02, sin(a) * 0.34))
			_cyl(c, 0.025, 0.42, Vector3(0, 0.12, 0), Steam.steel_mat(), Vector3.ZERO, 6)
			var stack := Node3D.new()
			stack.set_meta("dyn", true)
			c.add_child(stack)
			for j in 4:
				Steam.gear(stack, Vector3(0, j * 0.09 - 0.02, 0), Vector3(0, j * 0.4, 0), 0.075, brass if j % 2 == 0 else copper, 8)
			_spin(stack, Vector3.UP, 2.5 if k % 2 == 0 else -2.5)


# --- Auxiliary: one specialist module per ability type, on the left flank. ----------------------
static func _aux(root: Node3D, id: String, col: Color) -> void:
	var iron := Steam.iron()
	var brass := Steam.brass()
	var copper := Steam.copper()
	var dark := _dark()
	if id == "aux_blood":
		# Twin hydraulic pistons pumping a glass reservoir of red fluid: blood back into the hull.
		var red := Color(1.0, 0.22, 0.18)
		var tk := _grp(root, "Reservoir", Vector3(0, 0.05, 0))
		_cbox(tk, Vector3(0.5, 0.12, 0.3), Vector3(0, -0.5, 0), iron, 0.03)
		var fl := _cyl(tk, 0.16, 0.8, Vector3.ZERO, _glow(red, 2.2, 0.25, 1.6), Vector3.ZERO, 14)
		fl.set_meta("dyn", true)
		_cyl(tk, 0.2, 0.84, Vector3.ZERO, _glass(red), Vector3.ZERO, 14)
		for sy in [-1.0, 1.0]:
			_cyl(tk, 0.22, 0.08, Vector3(0, sy * 0.44, 0), brass, Vector3.ZERO, 14)
		for sx in [-1.0, 1.0]:
			var pg := _grp(root, "Piston", Vector3(sx * 0.34, -0.05, 0.0))
			_cyl(pg, 0.08, 0.7, Vector3.ZERO, iron, Vector3.ZERO, 10)
			var rod := _grp(pg, "Rod", Vector3(0, 0.38, 0))
			_cyl(rod, 0.035, 0.45, Vector3.ZERO, Steam.steel_mat(), Vector3.ZERO, 6)
			_cbox(rod, Vector3(0.2, 0.05, 0.05), Vector3(0, 0.24, 0), brass, 0.015)
			_osc(rod, Vector3.UP, 0.12, 5.0 if sx < 0.0 else 5.0, 0.0 if sx < 0.0 else PI)
		_hose(root, [Vector3(0.34, 0.3, 0), Vector3(0.2, 0.55, 0.15), Vector3(0.05, 0.5, 0.1), Vector3(0.0, 0.42, 0.0)], 0.03, dark)
	elif id == "aux_siphon":
		# A brass induction coil with a violet orb at the tip, arcing into a collector ring.
		var vio := Color(0.75, 0.45, 1.0)
		var cl := _grp(root, "Coil", Vector3(0, -0.1, 0))
		_cbox(cl, Vector3(0.5, 0.1, 0.5), Vector3(0, -0.4, 0), iron, 0.03)
		_cyl(cl, 0.12, 0.9, Vector3.ZERO, dark, Vector3.ZERO, 12)
		for k in 7:
			_cyl(cl, 0.21, 0.05, Vector3(0, -0.36 + k * 0.12, 0), copper if k % 2 == 0 else brass, Vector3.ZERO, 16)
		var orb := _grp(root, "Orb", Vector3(0, 0.55, 0))
		_sph(orb, 0.17, Vector3.ZERO, _glow(vio, 4.0, 0.4, 2.4))
		_spin(orb, Vector3.UP, 3.0)
		var ring := _grp(root, "Collector", Vector3(0, 0.55, 0))
		_cyl(ring, 0.3, 0.04, Vector3.ZERO, brass, Vector3.ZERO, 24)
		_cyl(ring, 0.25, 0.05, Vector3.ZERO, dark, Vector3.ZERO, 24)
		_spin(ring, Vector3.UP, -1.6)
		_hose(root, [Vector3(0, -0.45, 0), Vector3(-0.3, -0.5, 0.1), Vector3(-0.35, -0.7, 0.3), Vector3(-0.2, -0.8, 0.45)], 0.035, dark)
	else:
		# Thornback: a curved carapace plate bristling with brass-tipped spikes (reflects damage).
		var en := _enamel(col)
		var pl := _grp(root, "Carapace")
		_cbox(pl, Vector3(0.18, 0.95, 0.7), Vector3.ZERO, en, 0.05)
		_cbox(pl, Vector3(0.2, 0.08, 0.74), Vector3(0, 0.48, 0), brass, 0.02)
		_cbox(pl, Vector3(0.2, 0.08, 0.74), Vector3(0, -0.48, 0), brass, 0.02)
		for r in 3:
			for c in 2:
				var sp := _grp(pl, "Spike", Vector3(-0.1, 0.28 - r * 0.28, -0.17 + c * 0.34), Vector3(0, 0, PI * 0.5))
				_cyl(sp, 0.07, 0.34, Vector3(0, 0.17, 0), iron, Vector3.ZERO, 8, 0.0)
				_cyl(sp, 0.085, 0.06, Vector3.ZERO, brass, Vector3.ZERO, 8)
		_rivets(pl, Vector3(0.1, 0.4, -0.3), Vector3(0.1, 0.4, 0.3), 5, 0.025, iron)


# --- Mend: medical tank pack on the back. -----------------------------------------------------
static func _mend(root: Node3D, t: int, col: Color) -> void:
	var iron := Steam.iron()
	var brass := Steam.brass()
	var copper := Steam.copper()
	var n := t
	var gap := 0.3
	var w := maxf(0.62, gap * n + 0.2)
	var pk := _grp(root, "Pack")
	_cbox(pk, Vector3(w, 0.85, 0.24), Vector3(0, 0, 0.1), brass, 0.06)
	_cbox(pk, Vector3(w + 0.04, 0.1, 0.4), Vector3(0, -0.42, -0.04), iron, 0.03)
	_cbox(pk, Vector3(w + 0.04, 0.08, 0.4), Vector3(0, 0.42, -0.04), iron, 0.03)
	_rivets(pk, Vector3(-w * 0.42, 0.33, -0.03), Vector3(w * 0.42, 0.33, -0.03), n + 3, 0.028, iron)
	# Ivory plate with a glowing green cross on the flank.
	var cr := _grp(root, "Cross", Vector3(w * 0.5 + 0.02, 0.0, 0.05), Vector3(0, PI * 0.5, 0))
	_cbox(cr, Vector3(0.32, 0.32, 0.04), Vector3.ZERO, Steam.metal(Color(0.86, 0.82, 0.72), 0.0, 0.35), 0.02)
	var g := _glow(FLUID_GREEN, 3.5, 0.3, 2.0)
	_cbox(cr, Vector3(0.08, 0.24, 0.03), Vector3(0, 0, 0.025), g, 0.01)
	_cbox(cr, Vector3(0.24, 0.08, 0.03), Vector3(0, 0, 0.025), g, 0.01)
	for k in n:
		var x := (k - (n - 1) * 0.5) * gap
		var tk := _grp(root, "Tank", Vector3(x, -0.02, -0.18))
		var fl := _cyl(tk, 0.115, 0.62, Vector3.ZERO, _fluid(0.55 + 0.12 * k), Vector3.ZERO, 14)
		fl.set_meta("dyn", true)
		_cyl(tk, 0.13, 0.64, Vector3.ZERO, _glass(FLUID_GREEN), Vector3.ZERO, 14)
		for sy in [-1.0, 1.0]:
			_cyl(tk, 0.15, 0.08, Vector3(0, sy * 0.34, 0), brass, Vector3.ZERO, 14)
		_cyl(tk, 0.14, 0.03, Vector3(0, 0.08, 0), copper, Vector3.ZERO, 14)
		_cyl(tk, 0.035, 0.12, Vector3(0, 0.42, 0), copper, Vector3.ZERO, 8)
	# Feed hoses arcing over the shoulder.
	var hs := _grp(root, "Hoses")
	for k in n:
		var x := (k - (n - 1) * 0.5) * gap
		_hose(hs, [Vector3(x, 0.47, -0.18), Vector3(x, 0.7, -0.15), Vector3(x * 0.6 + 0.15, 0.72, 0.35), Vector3(x * 0.5 + 0.2, 0.5, 0.5)], 0.03, Steam.metal(Color(0.12, 0.13, 0.1), 0.0, 0.5, 0.0, 0.7))
	if t >= 2:
		# Hand pump on the flank, plunging steadily.
		var pm := _grp(root, "Pump", Vector3(-w * 0.5 - 0.1, 0.0, -0.02))
		_cyl(pm, 0.08, 0.55, Vector3.ZERO, iron, Vector3.ZERO, 10)
		_cyl(pm, 0.095, 0.05, Vector3(0, 0.28, 0), brass, Vector3.ZERO, 10)
		var plunger := Node3D.new()
		plunger.set_meta("dyn", true)
		plunger.position = Vector3(0, 0.38, 0)
		pm.add_child(plunger)
		_cyl(plunger, 0.03, 0.3, Vector3(0, 0.0, 0), Steam.steel_mat(), Vector3.ZERO, 6)
		_cbox(plunger, Vector3(0.24, 0.05, 0.05), Vector3(0, 0.16, 0), brass, 0.015)
		_osc(plunger, Vector3.UP, 0.08, 3.0, 0.0)
		_gauge(root, Vector3(0, 0.25, -0.02), Vector3(-PI * 0.5, 0, 0), 0.08)
	if t >= 3:
		# Panacea vessel crowned with a glowing halo.
		var pv := _grp(root, "Panacea", Vector3(0, 0.62, -0.02))
		_cyl(pv, 0.12, 0.12, Vector3(0, -0.06, 0), brass, Vector3.ZERO, 12, 0.08)
		_sph(pv, 0.13, Vector3(0, 0.12, 0), _glow(FLUID_GREEN.lerp(Color.WHITE, 0.25), 5.0, 0.4, 2.0))
		_sph(pv, 0.19, Vector3(0, 0.12, 0), _glass(FLUID_GREEN))
		var halo := Node3D.new()
		halo.name = "HWSpin"
		halo.set_meta("dyn", true)
		halo.position = Vector3(0, 0.38, 0)
		pv.add_child(halo)
		_anim.hw_spin = halo
		_torus(halo, 0.3, 0.035, Vector3.ZERO, _glow(FLUID_GREEN, 4.0, 0.4, 2.0), Vector3.ZERO)
		for k in 4:
			var a := TAU * k / 4.0
			_sph(halo, 0.035, Vector3(cos(a), 0, sin(a)) * 0.3, brass)


# --- Consumables (popup only): a brass-cornered field crate. ---------------------------------
static func _supplies(root: Node3D, _col: Color) -> void:
	var brass := Steam.brass()
	var cr := _grp(root, "Crate")
	_cbox(cr, Vector3(0.7, 0.38, 0.42), Vector3.ZERO, Steam.wood(), 0.03)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_cbox(cr, Vector3(0.1, 0.4, 0.1), Vector3(sx * 0.31, 0, sz * 0.17), brass, 0.02)
	_cbox(cr, Vector3(0.72, 0.05, 0.44), Vector3(0, 0.02, 0), Steam.iron(), 0.01)
	var lid := _grp(root, "Lid", Vector3(0, 0.22, 0))
	_cbox(lid, Vector3(0.18, 0.02, 0.06), Vector3(0, 0.0, 0), Steam.metal(Color(0.86, 0.82, 0.72), 0.0, 0.3), 0.005)
	_cbox(lid, Vector3(0.24, 0.025, 0.07), Vector3(0, 0.005, 0.1), _glow(FLUID_GREEN, 3.0), 0.005)
	_cbox(lid, Vector3(0.07, 0.025, 0.2), Vector3(0, 0.005, 0.1), _glow(FLUID_GREEN, 3.0), 0.005)
	_torus(lid, 0.12, 0.035, Vector3(0, 0.03, -0.06), Steam.iron(), Vector3(0, 0, 0)).scale = Vector3(1, 1, 0.4)


# ---------------------------------------------------------------------------------------------
# Morph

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


# ---------------------------------------------------------------------------------------------
# Animation registration (into the device being built)

static func _spin(n: Node3D, axis: Vector3, speed: float) -> void:
	_anim.spins.append([n, axis, speed])


static func _osc(n: Node3D, axis: Vector3, amp: float, speed: float, phase: float) -> void:
	n.set_meta("dyn", true)
	_anim.osc.append([n, n.position, axis, amp, speed, phase])


static func _wob(n: Node3D, axis: Vector3, amp: float, speed: float, phase: float) -> void:
	n.set_meta("dyn", true)
	_anim.wob.append([n, n.rotation, axis, amp, speed, phase])


static func _flick(n: Node3D, amt: float, speed: float) -> void:
	_anim.flick.append([n, n.scale, amt, speed, randf() * TAU])


## Crackling arcs from `from` (device space) to each point in `to`.
static func _arcs(root: Node3D, from: Vector3, to: Array, col: Color) -> void:
	var holder := Node3D.new()
	holder.name = "Arcs"
	holder.set_meta("dyn", true)
	root.add_child(holder)
	if _anim.bolts.is_empty():
		for v in 4:
			_anim.bolts.append(_bolt_mesh(v))
	var mat := _glow(col.lerp(Color.WHITE, 0.55), 8.0)
	for p in to:
		var mi := MeshInstance3D.new()
		mi.mesh = _anim.bolts[0]
		mi.material_override = mat
		mi.visible = false
		holder.add_child(mi)
		_anim.arcs.append([mi, from, p])


# ---------------------------------------------------------------------------------------------
# Geometry helpers

static func _grp(root: Node3D, nm: String, pos := Vector3.ZERO, rot := Vector3.ZERO) -> Node3D:
	var g := Node3D.new()
	g.name = nm
	g.position = pos
	g.rotation = rot
	root.add_child(g)
	return g


static func _mi(parent: Node3D, mesh: Mesh, pos: Vector3, mat: Material, rot := Vector3.ZERO, scl := Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	mi.scale = scl
	parent.add_child(mi)
	return mi


static func _cbox(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, c: float = -1.0) -> MeshInstance3D:
	if c < 0.0:
		c = minf(size.x, minf(size.y, size.z)) * 0.18
	return _mi(parent, _cbox_mesh(size, c), pos, mat)


static func _cyl(parent: Node3D, r: float, h: float, pos: Vector3, mat: Material, rot := Vector3.ZERO, segs := 16, r_top := -1.0) -> MeshInstance3D:
	var key := "cyl|%.3f|%.3f|%d|%.3f" % [r, h, segs, r_top]
	if not _cache.has(key):
		var c := CylinderMesh.new()
		c.bottom_radius = r
		c.top_radius = r if r_top < 0.0 else r_top
		c.height = h
		c.radial_segments = segs
		c.rings = 1
		_cache[key] = c
	return _mi(parent, _cache[key], pos, mat, rot)


static func _sph(parent: Node3D, r: float, pos: Vector3, mat: Material) -> MeshInstance3D:
	var key := "sph|%.3f" % r
	if not _cache.has(key):
		var s := SphereMesh.new()
		s.radius = r
		s.height = r * 2.0
		s.radial_segments = 16 if r > 0.06 else 8
		s.rings = 8 if r > 0.06 else 4
		_cache[key] = s
	return _mi(parent, _cache[key], pos, mat)


static func _torus(parent: Node3D, r: float, thick: float, pos: Vector3, mat: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var key := "tor|%.3f|%.3f" % [r, thick]
	if not _cache.has(key):
		var t := TorusMesh.new()
		t.inner_radius = r - thick * 0.5
		t.outer_radius = r + thick * 0.5
		t.rings = 24
		t.ring_segments = 8
		_cache[key] = t
	return _mi(parent, _cache[key], pos, mat, rot)


static func _basis_y(dir: Vector3) -> Basis:
	var y := dir.normalized()
	var ref := Vector3.FORWARD if absf(y.dot(Vector3.UP)) > 0.9 else Vector3.UP
	var x := ref.cross(y).normalized()
	return Basis(x, y, x.cross(y))


## Cylinder between two points.
static func _tube(parent: Node3D, a: Vector3, b: Vector3, r: float, mat: Material) -> MeshInstance3D:
	var mi := _cyl(parent, r, maxf(0.01, a.distance_to(b)), (a + b) * 0.5, mat, Vector3.ZERO, 6)
	mi.basis = _basis_y(b - a)
	return mi


## Flexible hose along a cubic bezier through four control points.
static func _hose(parent: Node3D, pts: Array, r: float, mat: Material) -> void:
	var p0: Vector3 = pts[0]
	var p1: Vector3 = pts[1]
	var p2: Vector3 = pts[2]
	var p3: Vector3 = pts[3]
	var prev := p0
	for i in range(1, 7):
		var u := i / 6.0
		var q := p0 * pow(1 - u, 3) + p1 * 3 * u * pow(1 - u, 2) + p2 * 3 * u * u * (1 - u) + p3 * pow(u, 3)
		_tube(parent, prev, q, r, mat)
		_sph(parent, r, q, mat)
		prev = q


static func _rivets(parent: Node3D, a: Vector3, b: Vector3, n: int, r: float, mat: Material) -> void:
	for i in n:
		_sph(parent, r, a.lerp(b, float(i) / maxf(1.0, n - 1)), mat)


## Pressure gauge facing local +Y of `rot`: brass bezel, ivory face, red needle that twitches.
static func _gauge(root: Node3D, pos: Vector3, rot: Vector3, r: float) -> Node3D:
	var g := _grp(root, "Gauge", pos, rot)
	_cyl(g, r * 1.2, r * 0.5, Vector3.ZERO, Steam.brass(), Vector3.ZERO, 16)
	_cyl(g, r, r * 0.12, Vector3(0, r * 0.26, 0), _face(), Vector3.ZERO, 16)
	for k in 5:
		var a := PI * 0.75 + k * PI * 0.375
		_cbox(g, Vector3(r * 0.08, r * 0.05, r * 0.22), Vector3(cos(a) * r * 0.75, r * 0.33, sin(a) * r * 0.75), _dark(), 0.003).rotation.y = -a + PI * 0.5
	var needle := Node3D.new()
	needle.position = Vector3(0, r * 0.36, 0)
	needle.rotation.y = -0.6
	needle.set_meta("dyn", true)
	g.add_child(needle)
	_cbox(needle, Vector3(r * 0.09, r * 0.05, r * 0.85), Vector3(0, 0, r * 0.35), _needle(), 0.004)
	_wob(needle, Vector3.UP, 0.25, 3.7, randf() * TAU)
	_sph(g, r * 0.12, Vector3(0, r * 0.38, 0), Steam.brass())
	return g


static func _cbox_mesh(size: Vector3, c: float) -> ArrayMesh:
	var key := "cbox|%.3f|%.3f|%.3f|%.3f" % [size.x, size.y, size.z, c]
	if _cache.has(key):
		return _cache[key]
	c = clampf(c, 0.002, minf(size.x, minf(size.y, size.z)) * 0.45)
	var hz := size.z * 0.5
	var rings: Array = [
		_ring(_crect(size.x - 2 * c, size.y - 2 * c, c * 0.42), Transform3D(Basis(), Vector3(0, 0, -hz))),
		_ring(_crect(size.x, size.y, c), Transform3D(Basis(), Vector3(0, 0, -hz + c))),
		_ring(_crect(size.x, size.y, c), Transform3D(Basis(), Vector3(0, 0, hz - c))),
		_ring(_crect(size.x - 2 * c, size.y - 2 * c, c * 0.42), Transform3D(Basis(), Vector3(0, 0, hz))),
	]
	var m := _loft(rings, true, true)
	_cache[key] = m
	return m


## Blade along +Z: thin hexagonal section tapering to a hooked point. Spine up, edge down.
static func _blade_mesh(thick: float, height: float, length: float) -> ArrayMesh:
	var key := "blade|%.3f|%.3f|%.3f" % [thick, height, length]
	if _cache.has(key):
		return _cache[key]
	var hh := height * 0.5
	var prof := PackedVector2Array([Vector2(0, hh), Vector2(thick * 0.5, hh * 0.6), Vector2(thick * 0.2, -hh * 0.7),
		Vector2(0, -hh), Vector2(-thick * 0.2, -hh * 0.7), Vector2(-thick * 0.5, hh * 0.6)])
	var rings: Array = []
	var steps := [[0.0, 1.0, 0.0], [0.55, 1.0, 0.0], [0.82, 0.8, -0.05], [1.0, 0.04, -0.25]]
	for s in steps:
		var sc: float = s[1]
		rings.append(_ring(prof, Transform3D(Basis().scaled(Vector3(sc, sc, 1)), Vector3(0, float(s[2]) * height, float(s[0]) * length))))
	var m := _loft(rings, true, true)
	_cache[key] = m
	return m


## Hooked claw along +Z curving down, `width` across.
static func _claw_mesh(length: float, width: float) -> ArrayMesh:
	var key := "claw|%.3f|%.3f" % [length, width]
	if _cache.has(key):
		return _cache[key]
	var prof := PackedVector2Array([Vector2(0, 0.09), Vector2(width * 0.35, 0.04), Vector2(width * 0.2, -0.07),
		Vector2(0, -0.09), Vector2(-width * 0.2, -0.07), Vector2(-width * 0.35, 0.04)])
	var rings: Array = []
	var n := 7
	for i in n:
		var u := float(i) / (n - 1)
		var ang := u * 1.1
		var pos := Vector3(0, -(1.0 - cos(ang)) * length * 0.55, sin(ang) * length * 0.75)
		var sc := lerpf(1.0, 0.05, pow(u, 1.6))
		rings.append(_ring(prof, Transform3D(Basis(Vector3.RIGHT, ang).scaled(Vector3(sc, sc, 1)), pos)))
	var m := _loft(rings, true, true)
	_cache[key] = m
	return m


## Unit cone, wide end at y = +0.5, tip at y = -0.5 (flames).
static func _cone_mesh() -> Mesh:
	if not _cache.has("cone"):
		var c := CylinderMesh.new()
		c.top_radius = 0.5
		c.bottom_radius = 0.0
		c.height = 1.0
		c.radial_segments = 16
		c.rings = 4
		c.cap_top = false
		c.cap_bottom = false
		_cache["cone"] = c
	return _cache["cone"]


## Jagged lightning bolt from z = 0 to z = -1 (thin box segments).
static func _bolt_mesh(seed_i: int) -> ArrayMesh:
	var key := "bolt|%d" % seed_i
	if _cache.has(key):
		return _cache[key]
	var rng := RandomNumberGenerator.new()
	rng.seed = 7919 * (seed_i + 1)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var seg := BoxMesh.new()
	seg.size = Vector3(0.025, 0.025, 1.0)
	var prev := Vector3.ZERO
	var n := 7
	for i in range(1, n + 1):
		var u := float(i) / n
		var p := Vector3(0, 0, -u)
		if i < n:
			p += Vector3(rng.randf_range(-0.09, 0.09), rng.randf_range(-0.09, 0.09), 0)
		var d := p - prev
		var b := Basis.looking_at(d.normalized(), Vector3.UP).scaled_local(Vector3(1, 1, d.length()))
		st.append_from(seg, 0, Transform3D(b, (prev + p) * 0.5))
		prev = p
	var m := st.commit()
	_cache[key] = m
	return m


static func _crect(w: float, h: float, c: float) -> PackedVector2Array:
	var hw := w * 0.5
	var hh := h * 0.5
	c = minf(c, minf(hw, hh) * 0.95)
	return PackedVector2Array([Vector2(hw - c, hh), Vector2(hw, hh - c), Vector2(hw, -hh + c), Vector2(hw - c, -hh),
		Vector2(-hw + c, -hh), Vector2(-hw, -hh + c), Vector2(-hw, hh - c), Vector2(-hw + c, hh)])


static func _ring(prof: PackedVector2Array, xf: Transform3D) -> PackedVector3Array:
	var out := PackedVector3Array()
	for p in prof:
		out.append(xf * Vector3(p.x, p.y, 0))
	return out


static func _centroid(r: PackedVector3Array) -> Vector3:
	var s := Vector3.ZERO
	for p in r:
		s += p
	return s / maxf(1.0, r.size())


## Flat-shaded loft through rings of equal vertex count, optional fan caps.
static func _loft(rings: Array, cap0: bool, cap1: bool) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var first: PackedVector3Array = rings[0]
	var n := first.size()
	for i in rings.size() - 1:
		var a: PackedVector3Array = rings[i]
		var b: PackedVector3Array = rings[i + 1]
		var cen := (_centroid(a) + _centroid(b)) * 0.5
		for k in n:
			var k2 := (k + 1) % n
			_tri(st, a[k], a[k2], b[k2], cen)
			_tri(st, a[k], b[k2], b[k], cen)
	if cap0:
		var r0: PackedVector3Array = rings[0]
		var c0 := _centroid(r0)
		var ref0 := c0 + (c0 - _centroid(rings[1])).normalized() * -1.0
		for k in n:
			_tri(st, c0, r0[k], r0[(k + 1) % n], ref0)
	if cap1:
		var r1: PackedVector3Array = rings[rings.size() - 1]
		var c1 := _centroid(r1)
		var ref1 := c1 + (c1 - _centroid(rings[rings.size() - 2])).normalized() * -1.0
		for k in n:
			_tri(st, c1, r1[k], r1[(k + 1) % n], ref1)
	st.generate_tangents()
	return st.commit()


## One flat triangle, wound so its front face points away from `inside`.
static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, inside: Vector3) -> void:
	var nrm := (b - a).cross(c - a)
	if nrm.length_squared() < 1e-12:
		return
	var out := (a + b + c) / 3.0 - inside
	# Godot's front faces wind clockwise: the raw cross product of a front face points inward.
	if nrm.dot(out) > 0.0:
		var tmp := b
		b = c
		c = tmp
		nrm = -nrm
	var fn := -nrm.normalized()
	for p in [a, b, c]:
		var v: Vector3 = p
		st.set_normal(fn)
		var uv := Vector2(v.x + v.z, v.y) if absf(fn.y) < 0.7 else Vector2(v.x, v.z)
		st.set_uv(uv)
		st.add_vertex(v)


## Merge static meshes inside an assembly piece, one mesh per material (dyn subtrees stay).
static func _bake(group: Node3D) -> void:
	if group.has_meta("dyn"):
		return   # the arc holder is animated (HWAnim keeps references to its meshes)
	var by_mat := {}
	var victims: Array = []
	for node in group.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.get_child_count() > 0 or mi.material_override == null or mi.mesh == null:
			continue
		if not (mi.mesh is ArrayMesh) or mi.mesh.get_surface_count() == 0 or (mi.mesh.surface_get_format(0) & Mesh.ARRAY_FORMAT_TANGENT) == 0:
			continue
		var xf := mi.transform
		var p := mi.get_parent()
		var dyn := mi.has_meta("dyn")
		while p != group and not dyn:
			if p.has_meta("dyn"):
				dyn = true
			xf = (p as Node3D).transform * xf
			p = p.get_parent()
		if dyn:
			continue
		var m := mi.material_override
		if not by_mat.has(m):
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			by_mat[m] = st
		(by_mat[m] as SurfaceTool).append_from(mi.mesh, 0, xf)
		victims.append(mi)
	if victims.size() < 2:
		return
	for v in victims:
		(v as Node).get_parent().remove_child(v)
		(v as Node).free()
	for m in by_mat:
		var out := MeshInstance3D.new()
		out.mesh = (by_mat[m] as SurfaceTool).commit()
		out.material_override = m
		group.add_child(out)


# ---------------------------------------------------------------------------------------------
# Materials

static func _enamel(col: Color) -> Material:
	# Red's plating is bare titanium; blue's takes the team colour.
	if col.is_equal_approx(D.TEAM_COLORS[D.TEAM_RED]):
		return Steam.metal(D.TEAM_ENAMEL[D.TEAM_RED].darkened(0.1), 0.0, 0.3, 1.0, 0.38)
	return Steam.metal(col.darkened(0.22), 0.0, 0.35, 0.0, 0.42)


static func _dark() -> Material:
	return Steam.metal(Color(0.07, 0.065, 0.06), 0.0, 0.8, 0.0, 0.75)


static func _glow(col: Color, energy: float, pulse: float = 0.0, speed: float = 2.0) -> ShaderMaterial:
	var key := "glow|%s|%.2f|%.2f|%.2f" % [col.to_html(false), energy, pulse, speed]
	if _cache.has(key):
		return _cache[key]
	var m := ShaderMaterial.new()
	m.shader = GLOW_SH
	m.set_shader_parameter("color", col)
	m.set_shader_parameter("energy", energy)
	m.set_shader_parameter("pulse", pulse)
	m.set_shader_parameter("speed", speed)
	_cache[key] = m
	return m


static func _glass(col: Color) -> ShaderMaterial:
	var key := "glass|%s" % col.to_html(false)
	if _cache.has(key):
		return _cache[key]
	var m := ShaderMaterial.new()
	m.shader = GLASS_SH
	m.set_shader_parameter("glow", col)
	m.set_shader_parameter("glow_energy", 0.6)
	m.render_priority = 1
	_cache[key] = m
	return m


static func _flame(col: Color) -> ShaderMaterial:
	var key := "flame|%s" % col.to_html(false)
	if _cache.has(key):
		return _cache[key]
	var m := ShaderMaterial.new()
	m.shader = FLAME_SH
	m.set_shader_parameter("mid", col)
	m.set_shader_parameter("tip", col.darkened(0.45))
	m.render_priority = 2
	_cache[key] = m
	return m


static func _fluid(fill: float) -> ShaderMaterial:
	var key := "fluid|%.2f" % fill
	if _cache.has(key):
		return _cache[key]
	var m := ShaderMaterial.new()
	m.shader = FLUID_SH
	m.set_shader_parameter("color", FLUID_GREEN)
	m.set_shader_parameter("fill", fill)
	m.set_shader_parameter("half_h", 0.31)
	_cache[key] = m
	return m


static func _face() -> Material:
	if not _cache.has("face"):
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.9, 0.85, 0.72)
		m.roughness = 0.5
		m.emission_enabled = true
		m.emission = Color(0.9, 0.82, 0.6)
		m.emission_energy_multiplier = 0.35
		_cache["face"] = m
	return _cache["face"]


static func _needle() -> Material:
	if not _cache.has("needle"):
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.85, 0.12, 0.08)
		m.emission_enabled = true
		m.emission = Color(1.0, 0.2, 0.1)
		m.emission_energy_multiplier = 0.8
		_cache["needle"] = m
	return _cache["needle"]
