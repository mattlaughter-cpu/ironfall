extends RefCounted
## Platform identity: per-frame metal palette for the mech skin, and bolt-on parts that ride the
## skeleton (pauldrons, smokestacks, blades, mortar, tesla coil). Parts are top_level children of
## the hero and follow a bone's position plus the hero's facing every frame (see hero.update_parts).

const D = preload("res://scripts/data.gd")
const Steam = preload("res://scripts/steam.gd")

const PALETTES := {
	# Assault: blackened iron hull, brass trim, heavy team enamel.
	"assault": {"light": Color(0.42, 0.41, 0.4), "mid": Color(0.17, 0.16, 0.155), "dark": Color(0.05, 0.048, 0.045), "trim": Color(0.82, 0.62, 0.3), "enamel_amount": 1.0, "trim_glow": 0.0, "metallic": 0.7, "patina": 0.2},
	# Skirmish: bright copper body, thin team stripes, verdigris.
	"skirmish": {"light": Color(0.8, 0.45, 0.25), "mid": Color(0.4, 0.21, 0.12), "dark": Color(0.08, 0.06, 0.05), "trim": Color(0.85, 0.66, 0.32), "enamel_amount": 0.35, "trim_glow": 0.0, "metallic": 0.92, "patina": 0.8},
	# Artillery: polished brass, team enamel plates, copper trim.
	"artillery": {"light": Color(0.86, 0.66, 0.32), "mid": Color(0.45, 0.33, 0.17), "dark": Color(0.09, 0.08, 0.06), "trim": Color(0.7, 0.36, 0.2), "enamel_amount": 0.85, "trim_glow": 0.0, "metallic": 0.92, "patina": 0.4},
	# Reactor: pale steel and gunmetal, glowing team-coloured conduits.
	"reactor": {"light": Color(0.66, 0.68, 0.7), "mid": Color(0.24, 0.25, 0.27), "dark": Color(0.06, 0.06, 0.07), "trim": Color(0.3, 0.3, 0.32), "enamel_amount": 0.3, "trim_glow": 2.2, "metallic": 0.95, "patina": 0.1},
	# Crawler: soot-streaked gunmetal, riveted brass, heavy team enamel, lots of patina.
	"crawler": {"light": Color(0.5, 0.48, 0.42), "mid": Color(0.2, 0.19, 0.16), "dark": Color(0.05, 0.045, 0.04), "trim": Color(0.8, 0.6, 0.28), "enamel_amount": 0.9, "trim_glow": 0.0, "metallic": 0.6, "patina": 0.55},
	# Gyro: ivory lacquer and polished brass, like a gentleman's airship.
	"aero": {"light": Color(0.88, 0.82, 0.68), "mid": Color(0.5, 0.38, 0.22), "dark": Color(0.12, 0.08, 0.05), "trim": Color(0.9, 0.7, 0.35), "enamel_amount": 0.55, "trim_glow": 0.0, "metallic": 0.75, "patina": 0.15},
	# Marksman automaton (humanoid rig skins itself; kept for completeness).
	"marksman": {"light": Color(0.74, 0.55, 0.28), "mid": Color(0.3, 0.22, 0.12), "dark": Color(0.06, 0.05, 0.04), "trim": Color(0.9, 0.7, 0.35), "enamel_amount": 0.4, "trim_glow": 0.0, "metallic": 0.9, "patina": 0.2},
	# Tracker: dark gunmetal hunting livery with oxidised bronze and a hot amber trim.
	"tracker": {"light": Color(0.36, 0.38, 0.34), "mid": Color(0.14, 0.15, 0.13), "dark": Color(0.035, 0.035, 0.03), "trim": Color(0.95, 0.55, 0.2), "enamel_amount": 0.6, "trim_glow": 1.2, "metallic": 0.8, "patina": 0.45},
	# Clinic: boiled linen and polished brass, with glowing green-glass reservoirs.
	"clinic": {"light": Color(0.9, 0.88, 0.8), "mid": Color(0.55, 0.5, 0.38), "dark": Color(0.12, 0.1, 0.08), "trim": Color(0.45, 0.75, 0.5), "enamel_amount": 0.7, "trim_glow": 0.6, "metallic": 0.45, "patina": 0.1},
	# Bulwark: near-black iron, thick, barely any shine.
	"bulwark": {"light": Color(0.32, 0.33, 0.34), "mid": Color(0.12, 0.12, 0.13), "dark": Color(0.03, 0.03, 0.032), "trim": Color(0.72, 0.58, 0.28), "enamel_amount": 0.85, "trim_glow": 0.0, "metallic": 0.55, "patina": 0.25},
	# Foundry: heat-stained iron and a live ember trim.
	"foundry": {"light": Color(0.55, 0.32, 0.18), "mid": Color(0.22, 0.12, 0.08), "dark": Color(0.05, 0.03, 0.02), "trim": Color(1.0, 0.45, 0.12), "enamel_amount": 0.4, "trim_glow": 1.6, "metallic": 0.7, "patina": 0.35},
}


static func apply_palette(mat: ShaderMaterial, frame: String, team: int) -> void:
	var p: Dictionary = PALETTES[frame]
	mat.set_shader_parameter("light_metal", p.light)
	mat.set_shader_parameter("mid_metal", p.mid)
	mat.set_shader_parameter("dark_metal", p.dark)
	mat.set_shader_parameter("trim", D.TEAM_COLORS[team] if frame == "reactor" else p.trim)
	mat.set_shader_parameter("enamel_amount", p.enamel_amount)
	mat.set_shader_parameter("trim_glow", p.trim_glow)
	mat.set_shader_parameter("light_metallic", p.metallic)
	mat.set_shader_parameter("patina", p.patina)


## Returns an Array of {node, bone, offset, basis, spin?} for hero.update_parts().
static func build(hero) -> Array:
	var parts: Array = []
	var col: Color = D.TEAM_COLORS[hero.team]
	var enamel := Steam.metal(Color(0.1, 0.22, 0.5) if hero.team == D.TEAM_BLUE else Color(0.5, 0.1, 0.08), 0.0, 0.35, 1.0, 0.45)
	var brass := Steam.brass(1.0)
	var copper := Steam.copper()
	var iron := Steam.iron(1.0)
	var glow := Steam.glow(col, 3.0)
	var steel := Steam.metal(Steam.STEEL, 0.0, 0.3, 0.0, 0.3)
	match hero.spec.frame:
		"assault":
			for side in [-1.0, 1.0]:
				var arm := "UpperArm.L" if side > 0 else "UpperArm.R"
				var pd := _part(hero)
				Steam.box(pd, Vector3(1.1, 0.45, 1.15), Vector3.ZERO, iron)
				Steam.box(pd, Vector3(0.9, 0.24, 0.95), Vector3(0, 0.32, 0), enamel)
				Steam.cyl(pd, 0.12, 0.26, Vector3(0, 0.55, 0), brass, 8)
				parts.append({"node": pd, "bone": arm, "offset": Vector3(0.15 * side, 0.55, 0), "basis": Basis(Vector3(0, 0, 1), -0.3 * side)})
			var stacks := _part(hero)
			for side in [-1.0, 1.0]:
				Steam.chimney(stacks, Vector3(0.55 * side, 0, 0), 2.0, 0.24, 0.6)
			Steam.box(stacks, Vector3(1.7, 0.5, 0.6), Vector3(0, 0.1, 0.15), iron)
			parts.append({"node": stacks, "bone": "Chest", "offset": Vector3(0, 0.3, -1.15), "basis": Basis(Vector3.RIGHT, -0.15)})
			var grille := _part(hero)
			Steam.box(grille, Vector3(1.0, 0.55, 0.2), Vector3.ZERO, brass)
			for k in 3:
				Steam.box(grille, Vector3(0.85, 0.07, 0.24), Vector3(0, -0.17 + k * 0.17, 0.02), Steam.glow(Color(1.0, 0.55, 0.2), 2.5))
			parts.append({"node": grille, "bone": "Torso", "offset": Vector3(0, -0.1, 0.75), "basis": Basis()})
		"skirmish":
			for side in [-1.0, 1.0]:
				var bl := _part(hero)
				Steam.box(bl, Vector3(0.12, 0.32, 2.3), Vector3(0, 0, 1.0), steel)
				Steam.box(bl, Vector3(0.14, 0.07, 2.1), Vector3(0, -0.18, 1.1), glow)
				Steam.cyl(bl, 0.28, 0.5, Vector3.ZERO, copper, 10).rotation.z = PI * 0.5
				parts.append({"node": bl, "bone": "Chest", "offset": Vector3(1.0 * side, 0.2, 0.1), "basis": Basis(Vector3.RIGHT, -0.12) * Basis(Vector3.UP, -0.12 * side)})
			var fins := _part(hero)
			for k in 3:
				var fin := MeshInstance3D.new()
				var pm := PrismMesh.new()
				pm.size = Vector3(1.0 - k * 0.2, 1.1 - k * 0.2, 0.08)
				fin.mesh = pm
				fin.material_override = copper
				fin.position = Vector3(0, 0.45, -k * 0.55)
				fin.rotation.y = PI * 0.5
				fins.add_child(fin)
			var g := Steam.gear(fins, Vector3(0, 0, -0.5), Vector3(PI * 0.5, 0, 0), 0.5, brass, 10)
			g.name = "PartSpin"
			parts.append({"node": fins, "bone": "Chest", "offset": Vector3(0, 0.5, -0.6), "basis": Basis(), "spin": g})
		"artillery":
			var mortar := _part(hero)
			var barrel := Steam.cyl(mortar, 0.32, 2.5, Vector3(0, 1.25, 0), brass, 16)
			Steam.band(mortar, 0.36, Vector3(0, 0.6, 0), iron, 0.16)
			Steam.band(mortar, 0.36, Vector3(0, 1.7, 0), iron, 0.16)
			Steam.cyl(mortar, 0.42, 0.4, Vector3(0, 2.5, 0), iron, 16, 0.38)
			Steam.box(mortar, Vector3(0.8, 0.5, 0.8), Vector3(0, 0, 0), iron)
			parts.append({"node": mortar, "bone": "Chest", "offset": Vector3(-0.75, 0.6, -0.8), "basis": Basis(Vector3.RIGHT, 0.75) * Basis(Vector3.FORWARD, 0.15)})
			var drum := _part(hero)
			Steam.cyl(drum, 0.62, 1.0, Vector3.ZERO, copper, 16).rotation.z = PI * 0.5
			Steam.band(drum, 0.64, Vector3(0.35, 0, 0), brass, 0.12).rotation.z = PI * 0.5
			Steam.band(drum, 0.64, Vector3(-0.35, 0, 0), brass, 0.12).rotation.z = PI * 0.5
			parts.append({"node": drum, "bone": "Chest", "offset": Vector3(0.75, 0.2, -0.9), "basis": Basis()})
			var scope := _part(hero)
			Steam.cyl(scope, 0.16, 0.9, Vector3.ZERO, brass, 10).rotation.x = PI * 0.5
			Steam.sphere(scope, 0.15, Vector3(0, 0, 0.46), glow)
			parts.append({"node": scope, "bone": "Head", "offset": Vector3(0.55, 0.15, 0.2), "basis": Basis()})
			Steam.steam(mortar, Vector3(0, 2.8, 0), 0.4, 0.2)
		"clinic":
			var rack := _part(hero)
			Steam.box(rack, Vector3(1.1, 0.9, 0.4), Vector3.ZERO, brass)
			for sx in [-1.0, 0.0, 1.0]:
				var jar := Steam.cyl(rack, 0.16, 0.7, Vector3(0.32 * sx, 0.1, 0.28), Steam.glow(Color(0.4, 0.95, 0.55), 2.4), 12)
				jar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				Steam.band(rack, 0.18, Vector3(0.32 * sx, 0.4, 0.28), copper, 0.06)
			parts.append({"node": rack, "bone": "Chest", "offset": Vector3(0, 0.2, -0.9), "basis": Basis()})
			var cross := _part(hero)
			Steam.box(cross, Vector3(0.16, 0.9, 0.1), Vector3.ZERO, brass)
			Steam.box(cross, Vector3(0.7, 0.16, 0.1), Vector3(0, 0.15, 0), brass)
			Steam.sphere(cross, 0.12, Vector3(0, 0.55, 0), Steam.glow(Color(0.5, 1.0, 0.6), 2.0))
			parts.append({"node": cross, "bone": "Chest", "offset": Vector3(0, 0.3, 0.7), "basis": Basis()})
		"bulwark":
			for side in [-1.0, 1.0]:
				var pauldron := _part(hero)
				Steam.box(pauldron, Vector3(1.4, 0.45, 1.5), Vector3.ZERO, iron)
				Steam.box(pauldron, Vector3(1.15, 0.2, 1.2), Vector3(0, 0.28, 0), enamel)
				Steam.cyl(pauldron, 0.16, 0.3, Vector3(0, 0.5, 0), brass, 8)
				var arm := "UpperArm.L" if side > 0 else "UpperArm.R"
				parts.append({"node": pauldron, "bone": arm, "offset": Vector3(0.15 * side, 0.15, 0.05), "basis": Basis()})
			var magnet := _part(hero)
			var ring := Steam.cyl(magnet, 0.7, 0.16, Vector3.ZERO, copper, 24, 0.45)
			ring.rotation.x = PI * 0.5
			ring.name = "PartSpin"
			Steam.cyl(magnet, 0.18, 0.3, Vector3.ZERO, glow, 12).rotation.x = PI * 0.5
			parts.append({"node": magnet, "bone": "Chest", "offset": Vector3(0, 0.15, 0.85), "basis": Basis(), "spin": ring})
		"foundry":
			var nozzle := _part(hero)
			Steam.cyl(nozzle, 0.22, 1.4, Vector3(0, 0, 0.6), iron, 12).rotation.x = PI * 0.5
			Steam.cyl(nozzle, 0.32, 0.3, Vector3(0, 0, 1.3), brass, 12, 0.16).rotation.x = PI * 0.5
			Steam.sphere(nozzle, 0.14, Vector3(0, 0, 1.5), Steam.glow(Color(1.0, 0.4, 0.1), 3.0))
			parts.append({"node": nozzle, "bone": "Chest", "offset": Vector3(0.9, 0.1, 0.3), "basis": Basis(Vector3.RIGHT, -0.15)})
			var stack := _part(hero)
			Steam.chimney(stack, Vector3.ZERO, 2.2, 0.28, 0.8)
			parts.append({"node": stack, "bone": "Chest", "offset": Vector3(-0.4, 0.5, -0.8), "basis": Basis()})
		"tracker":
			# Seeker-hook launcher on the right shoulder, with a drum of chain.
			var hk := _part(hero)
			Steam.cyl(hk, 0.22, 1.6, Vector3(0, 0, 0.5), iron, 12).rotation.x = PI * 0.5
			Steam.band(hk, 0.26, Vector3(0, 0, 1.2), brass, 0.12).rotation.x = PI * 0.5
			var barb := MeshInstance3D.new()
			var pm2 := PrismMesh.new()
			pm2.size = Vector3(0.55, 0.5, 0.12)
			barb.mesh = pm2
			barb.material_override = steel
			barb.position = Vector3(0, 0, 1.45)
			barb.rotation.x = PI * 0.5
			hk.add_child(barb)
			Steam.cyl(hk, 0.42, 0.45, Vector3(0, -0.05, -0.25), copper, 16).rotation.z = PI * 0.5
			Steam.box(hk, Vector3(0.5, 0.35, 0.6), Vector3(0, -0.3, -0.1), iron)
			parts.append({"node": hk, "bone": "Chest", "offset": Vector3(-0.95, 0.55, 0.1), "basis": Basis(Vector3.RIGHT, -0.08)})
			# Sensor mast with a spinning scent-dish on the back.
			var mast := _part(hero)
			Steam.cyl(mast, 0.07, 1.6, Vector3(0, 0.8, 0), brass, 8)
			var dish := Node3D.new()
			dish.name = "PartSpin"
			dish.position = Vector3(0, 1.65, 0)
			mast.add_child(dish)
			var d := Steam.cyl(dish, 0.5, 0.08, Vector3(0, 0, 0.1), copper, 18, 0.15)
			d.rotation.x = PI * 0.5
			Steam.sphere(dish, 0.1, Vector3(0, 0, 0.35), glow)
			Steam.box(mast, Vector3(0.6, 0.4, 0.4), Vector3(0, 0.0, 0), iron)
			parts.append({"node": mast, "bone": "Chest", "offset": Vector3(0.45, 0.6, -0.7), "basis": Basis(), "spin": dish})
			# Amber "nose" grille on the head: the scent tracker.
			var nose := _part(hero)
			Steam.box(nose, Vector3(0.6, 0.22, 0.12), Vector3.ZERO, Steam.glow(Color(1.0, 0.6, 0.2), 3.0))
			Steam.box(nose, Vector3(0.7, 0.06, 0.16), Vector3(0, 0.15, 0), brass)
			Steam.box(nose, Vector3(0.7, 0.06, 0.16), Vector3(0, -0.15, 0), brass)
			parts.append({"node": nose, "bone": "Head", "offset": Vector3(0, 0.0, 0.75), "basis": Basis()})
		"reactor":
			var coil := _part(hero)
			Steam.cyl(coil, 0.5, 0.5, Vector3(0, 0, 0), iron, 12)
			Steam.cyl(coil, 0.18, 2.2, Vector3(0, 1.3, 0), steel, 10)
			for k in 6:
				Steam.band(coil, 0.42 - k * 0.035, Vector3(0, 0.55 + k * 0.32, 0), copper, 0.14)
			var orb := Steam.sphere(coil, 0.42, Vector3(0, 2.6, 0), Steam.glow(col, 5.0))
			var l := OmniLight3D.new()
			l.light_color = col
			l.light_energy = 2.0
			l.omni_range = 6.0
			l.position = Vector3(0, 2.6, 0)
			coil.add_child(l)
			var arcs: Array = []
			for k in 3:
				var arc := MeshInstance3D.new()
				var bm := BoxMesh.new()
				bm.size = Vector3(0.05, 0.05, 1.0)
				arc.mesh = bm
				arc.material_override = Steam.glow(col.lightened(0.5), 8.0)
				coil.add_child(arc)
				arcs.append(arc)
			parts.append({"node": coil, "bone": "Chest", "offset": Vector3(0, 0.35, -0.95), "basis": Basis(), "arcs": arcs, "orb": orb})
			for side in [-1.0, 1.0]:
				var cap := _part(hero)
				Steam.cyl(cap, 0.2, 1.4, Vector3.ZERO, Steam.glow(col, 2.0), 10)
				Steam.cyl(cap, 0.26, 0.2, Vector3(0, 0.75, 0), brass, 10)
				Steam.cyl(cap, 0.26, 0.2, Vector3(0, -0.75, 0), brass, 10)
				parts.append({"node": cap, "bone": "Chest", "offset": Vector3(0.85 * side, 0.0, -0.55), "basis": Basis(Vector3.FORWARD, 0.2 * side)})
	for p in parts:
		for mi in (p.node as Node3D).find_children("*", "MeshInstance3D", true, false):
			(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	return parts


static func _part(hero) -> Node3D:
	var n := Node3D.new()
	n.top_level = true
	hero.add_child(n)
	return n
