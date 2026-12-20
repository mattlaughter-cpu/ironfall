extends RefCounted
## Blender-built platform kits. tools/kits/<hero>.py models every slot of a hero's signature kit in
## four tiers and exports assets/kits/<hero>.glb. Each slot belongs to one shop family: buying or
## upgrading an item of that family swaps the slot's piece for the next tier (with the hardware
## "assembly" morph), so the mech's own kit grows with its build instead of getting a generic
## bolt-on. Selling drops it back.
##
## Inside a piece (see tools/kits/kitlib.py):
##   "<slot>_t<tier>[suffix]"                    the piece root; suffixes (_L, _R, _FL, _FR) are extra
##                                                mounts (shoulders, feet) of the same slot
##   "anim-<type>-<axis>-<a>-<b>-<n>"             animated child, pivot = its origin. Numbers are x100.
##       spin    a = rad/s
##       piston  a = amplitude, b = rad/s
##       throb   a = scale amplitude, b = rad/s
##       flicker a = scale amplitude, b = speed
##       swing   a = natural frequency (Hz), b = damping ratio   (physics: hangs and lags behind
##               the part's real acceleration, so chains and hoses swing as the mech walks/turns)
##       recoil  a = kick distance along -axis (spring-damped, fired by casts and attacks)
##   "fx-steam-<amount>-<n>" / "fx-frost-<amount>-<n>"  emitter markers

const D = preload("res://scripts/data.gd")
const Steam = preload("res://scripts/steam.gd")
const Parts = preload("res://scripts/platform_parts.gd")
const Hardware = preload("res://scripts/hardware.gd")

const KITS := {
	"bellows": {"glb": "res://assets/kits/bellows.glb", "scale": 0.72, "slots": {
		"core": {"piece": "boiler", "mounts": {"": ["Chest", Vector3(-0.1, 0.15, -1.0), Vector3.ZERO]}},
		"energy": {"piece": "fuel", "mounts": {"": ["Chest", Vector3(0.62, -0.25, -0.55), Vector3.ZERO]}},
		"melee": {"piece": "lance", "mounts": {"": ["Chest", Vector3(-0.95, 0.05, 0.3), Vector3(-0.12, 0, 0)]}},
		"plating": {"piece": "armour", "mounts": {
			"": ["Chest", Vector3(0.05, 0.15, 0.62), Vector3.ZERO],
			"_L": ["UpperArm.L", Vector3(0.3, 0.32, -0.05), Vector3(0, 0, -0.4)],
			"_R": ["UpperArm.R", Vector3(-0.3, 0.32, -0.05), Vector3(0, 0, 0.4)]}},
	}},
	"icebox": {"glb": "res://assets/kits/icebox.glb", "scale": 0.74, "slots": {
		"core": {"piece": "tank", "mounts": {"": ["Chest", Vector3(0, 0.2, -1.05), Vector3.ZERO]}},
		"energy": {"piece": "emitter", "mounts": {"": ["Chest", Vector3(-0.95, 0.05, 0.3), Vector3(-0.12, 0, 0)]}},
		"plating": {"piece": "armour", "mounts": {
			"": ["Chest", Vector3(0.05, 0.15, 0.62), Vector3.ZERO],
			"_L": ["UpperArm.L", Vector3(0.3, 0.3, 0.0), Vector3(0, 0, -0.4)],
			"_R": ["UpperArm.R", Vector3(-0.3, 0.3, 0.0), Vector3(0, 0, 0.4)]}},
		"mobility": {"piece": "jets", "mounts": {
			"": ["Torso", Vector3(0, -0.3, -0.95), Vector3.ZERO],
			"_FL": ["Foot.L", Vector3(0, -0.05, 0.1), Vector3.ZERO],
			"_FR": ["Foot.R", Vector3(0, -0.05, 0.1), Vector3.ZERO]}},
	}},
}

const AXES := {"x": Vector3.RIGHT, "y": Vector3.UP, "z": Vector3.BACK}

static var _scenes := {}     # glb path -> instanced root (kept as a template, never in the tree)
static var _meshes := {}     # "rid|team" -> remapped mesh


## Free the cached templates (called when the match scene leaves the tree).
static func clear() -> void:
	for k in _scenes:
		if _scenes[k] != null:
			(_scenes[k] as Node).free()
	_scenes.clear()
	_meshes.clear()


static func has_kit(hero) -> bool:
	return KITS.has(String(hero.hero_id))


static func handles(hero, family: String) -> bool:
	return has_kit(hero) and KITS[hero.hero_id].slots.has(family)


## Build every slot at the tier the hero's current items give. Returns the part entries.
static func build(hero) -> Array:
	var out: Array = []
	hero.set_meta("kit_tiers", {})
	for fam in KITS[hero.hero_id].slots:
		out.append_array(_build_slot(hero, fam, _tier(hero, fam)))
	return out


## Re-check every slot against the items; swap the ones whose tier changed. `animate` plays the
## assembly morph on the new pieces (off when the hero isn't on screen).
static func refresh(hero, animate: bool = true) -> bool:
	if not has_kit(hero):
		return false
	var tiers: Dictionary = hero.get_meta("kit_tiers", {})
	var changed := false
	for fam in KITS[hero.hero_id].slots:
		var t := _tier(hero, fam)
		if int(tiers.get(fam, -1)) == t:
			continue
		changed = true
		# Drop the old pieces of this slot.
		for e in hero.parts.duplicate():
			if e.get("kit", "") == fam:
				hero.parts.erase(e)
				if is_instance_valid(e.node):
					(e.node as Node).queue_free()
		var fresh := _build_slot(hero, fam, t)
		hero.parts.append_array(fresh)
		if animate and hero.visible:
			for e in fresh:
				Hardware.assemble(e.node, 1.3, 0.5)
	if changed:
		hero.update_parts(0.0)
		hero.collect_flash_meshes()
	return changed


static func _tier(hero, fam: String) -> int:
	var t := 0
	for id in hero.items:
		var it: Dictionary = D.ITEMS[id]
		if it.family == fam:
			t = maxi(t, int(it.tier))
	return clampi(t, 0, 3)


static func _build_slot(hero, fam: String, tier: int) -> Array:
	var tiers: Dictionary = hero.get_meta("kit_tiers", {})
	tiers[fam] = tier
	hero.set_meta("kit_tiers", tiers)
	var out := pieces(String(hero.hero_id), hero.team, fam, tier)
	for e in out:
		var node: Node3D = e.node
		node.top_level = true
		hero.add_child(node)
	return out


## Fresh, unparented nodes for one slot at one tier, as part entries (also used by the shop's
## purchase popup to show what the upgrade adds).
static func pieces(hero_id: String, team: int, fam: String, tier: int) -> Array:
	var kit: Dictionary = KITS[hero_id]
	var slot: Dictionary = kit.slots[fam]
	var tmpl := _template(kit.glb)
	var out: Array = []
	if tmpl == null:
		return out
	for suffix in slot.mounts:
		var src := tmpl.find_child("%s_t%d%s" % [slot.piece, tier, suffix], false, false) as Node3D
		if src == null:
			continue
		var node := src.duplicate() as Node3D
		node.transform = Transform3D()
		var anims: Array = []
		_prepare(node, team, anims)
		var m: Array = slot.mounts[suffix]
		out.append({"node": node, "bone": m[0], "offset": m[1], "basis": Basis.from_euler(m[2]),
			"kit": fam, "anim": anims, "kscale": float(kit.get("scale", 1.0))})
	return out


static func _template(path: String) -> Node3D:
	if not _scenes.has(path):
		var ps: PackedScene = load(path)
		_scenes[path] = ps.instantiate() if ps else null
	return _scenes[path]


## Swap in the game's materials, collect animated nodes, spawn effects.
static func _prepare(node: Node, team: int, anims: Array) -> void:
	for c in node.get_children():
		_prepare(c, team, anims)
	var nm := String(node.name)
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		mi.mesh = _remap(mi.mesh, team)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	if nm.begins_with("anim-"):
		var f := nm.split("-")
		if f.size() >= 5:
			var a := {"node": node, "t": f[1], "axis": AXES.get(f[2], Vector3.UP),
				"a": float(f[3]) / 100.0, "b": float(f[4]) / 100.0,
				"base_pos": (node as Node3D).position, "base_rot": (node as Node3D).rotation,
				"base_scale": (node as Node3D).scale, "ph": randf() * TAU,
				"th": Vector2.ZERO, "w": Vector2.ZERO, "x": 0.0, "v": 0.0}
			anims.append(a)
	elif nm.begins_with("fx-"):
		var f2 := nm.split("-")
		var amt := float(f2[2]) / 100.0 if f2.size() > 2 else 1.0
		if f2[1] == "steam":
			Steam.steam(node as Node3D, Vector3.ZERO, amt, 0.18)
		elif f2[1] == "frost":
			_frost(node as Node3D, amt)


static func _remap(mesh: Mesh, team: int) -> Mesh:
	if mesh == null:
		return null
	var key := "%d|%d" % [mesh.get_rid().get_id(), team]
	if _meshes.has(key):
		return _meshes[key]
	var m2 := mesh.duplicate() as Mesh
	for s in m2.get_surface_count():
		var src := mesh.surface_get_material(s)
		var nm := String(src.resource_name) if src else ""
		m2.surface_set_material(s, material(nm, team))
	_meshes[key] = m2
	return m2


static func material(nm: String, team: int) -> Material:
	var blue: bool = team == D.TEAM_BLUE
	match nm:
		"brass":
			return Steam.brass(1.0)
		"copper":
			return Steam.copper()
		"iron":
			return Steam.iron(1.0)
		"steel":
			return Steam.metal(Steam.STEEL, 0.0, 0.3, 0.0, 0.3)
		"dark":
			return Steam.metal(Color(0.07, 0.065, 0.06), 0.0, 0.8, 0.6, 0.5)
		"enamel":
			return Steam.metal(Color(0.1, 0.22, 0.5) if blue else Color(0.5, 0.1, 0.08), 0.0, 0.35, 1.0, 0.45)
		"rubber":
			return Parts._std("rubber", Color(0.05, 0.045, 0.04), 0.0, 0.8)
		"leather":
			return Parts._std("leather", Color(0.26, 0.14, 0.07), 0.0, 0.7)
		"frost":
			return Parts._std("frost", Color(0.85, 0.94, 1.0), 0.0, 0.25, Color(0.25, 0.5, 0.7), 0.4)
		"firebrick":
			return Parts._std("firebrick", Color(0.42, 0.15, 0.09), 0.0, 0.85)
		"gauge_face":
			return Parts._std("gauge_face", Color(0.95, 0.9, 0.8), 0.0, 0.4)
		"glass_ice":
			return Parts._std("cryoglass", Color(0.55, 0.85, 1.0), 0.0, 0.05, Color(0.2, 0.65, 1.0), 1.2, 0.5)
		"glass_amber":
			return Parts._std("amberglass", Color(1.0, 0.62, 0.2), 0.0, 0.05, Color(1.0, 0.5, 0.1), 2.0, 0.75)
		"glow_hot":
			return Steam.glow(Color(1.0, 0.5, 0.15), 3.5)
		"glow_ice":
			return Steam.glow(Color(0.45, 0.85, 1.0), 4.0)
	return Steam.iron(1.0)


## Cold vapour: pale mist that rolls out and sinks.
static func _frost(parent: Node3D, amount: float) -> void:
	var p := Steam.steam(parent, Vector3.ZERO, amount * 0.7, 0.12)
	var pm := p.process_material as ParticleProcessMaterial
	pm.direction = Vector3(0, -0.2, 0)
	pm.spread = 60.0
	pm.initial_velocity_min = 0.4
	pm.initial_velocity_max = 1.2
	pm.gravity = Vector3(0, -1.2, 0)
	p.lifetime = 1.8
	var g := Gradient.new()
	g.set_color(0, Color(0.85, 0.95, 1.0, 0.0))
	g.add_point(0.15, Color(0.8, 0.93, 1.0, 0.45))
	g.set_color(g.get_point_count() - 1, Color(0.75, 0.9, 1.0, 0.0))
	var gt := GradientTexture1D.new()
	gt.gradient = g
	pm.color_ramp = gt


# --- Animation and secondary physics (called from hero.update_parts) -----------------------------

static func animate(e: Dictionary, delta: float, t: float, kick: float) -> void:
	for a in e.anim:
		var n: Node3D = a.node
		if not is_instance_valid(n):
			continue
		if not a.has("a"):   # entries built by platform_parts.gd use amp / speed
			a.a = float(a.get("speed", 1.0)) if a.t == "spin" else float(a.get("amp", 0.1))
			a.b = 0.0 if a.t == "spin" else float(a.get("speed", 1.0))
			a.ph = float(a.get("ph", 0.0))
			a.axis = a.get("axis", Vector3.UP)
			a.th = Vector2.ZERO
			a.w = Vector2.ZERO
			a.x = 0.0
			a.v = 0.0
		match String(a.t):
			"spin":
				n.rotate_object_local(a.axis, float(a.a) * delta)
			"piston":
				n.position = a.base_pos + a.axis * sin(t * float(a.b) + a.ph) * float(a.a)
			"throb":
				n.scale = a.base_scale * (1.0 + sin(t * float(a.b) + a.ph) * float(a.a))
			"flicker":
				var f := 1.0 + (sin(t * float(a.b)) * 0.5 + sin(t * float(a.b) * 2.3 + 1.7) * 0.3 + sin(t * float(a.b) * 4.1) * 0.2) * float(a.a)
				n.scale = a.base_scale * Vector3(f, 1.0 + (f - 1.0) * 1.6, f)
			"flap":
				n.rotation = a.base_rot + a.axis * sin(t * float(a.b) + float(a.ph)) * float(a.a)
			"swing":
				_swing(a, n, delta)
			"recoil":
				# Spring-damped kick back along -axis. `kick` > 0 on the frame a shot fires.
				var w := 22.0
				if kick > 0.0:
					a.v = -float(a.a) * w * 1.4
				var acc := -w * w * float(a.x) - 2.0 * 0.38 * w * float(a.v)
				a.v = float(a.v) + acc * delta
				a.x = float(a.x) + float(a.v) * delta
				n.position = a.base_pos + a.axis * float(a.x)


## A damped pendulum about the node's two horizontal axes, driven by the node's real world
## acceleration (bob of the walk cycle, starts, stops and turns), so it lags and settles naturally.
static func _swing(a: Dictionary, n: Node3D, delta: float) -> void:
	if delta <= 0.0:
		return
	var gp := n.global_position
	if not a.has("lp"):
		a.lp = gp
		a.lv = Vector3.ZERO
		return
	var vel: Vector3 = (gp - a.lp) / delta
	var acc: Vector3 = ((vel - a.lv) / delta).limit_length(60.0)
	a.lp = gp
	a.lv = vel
	var par := n.get_parent() as Node3D
	var local := par.global_basis.inverse() * acc if par else acc
	var w := TAU * float(a.a)
	var z := float(a.b)
	var th: Vector2 = a.th
	var wv: Vector2 = a.w
	# Equilibrium lean is the pendulum's: tan(theta) = a / g, softened a little. x leans about local Z
	# (sideways), y about local X (fore/aft); a weight hanging below lags behind the acceleration.
	var target := Vector2(-local.x, local.z) / 9.8 * 0.7
	var ang := (target - th) * (w * w) - wv * (2.0 * z * w)
	wv += ang * delta
	th += wv * delta
	th = th.clamp(Vector2(-0.8, -0.8), Vector2(0.8, 0.8))
	a.th = th
	a.w = wv
	n.rotation = a.base_rot + Vector3(th.y, 0.0, th.x)
