extends Node3D
## Homing auto-attack projectiles and linear skillshots.
##
## Every attacker fires its own kind of round (see style_for): Tesla a crackling arc orb, Ironclad
## an iron cannonball, Zephyr a fletched brass harpoon, Salve a glass syringe dart, Bellows a blob
## of molten slag, Deadeye a hot rifle tracer, Longbow and towers steam rockets, ranged minions
## small team bolts and siege minions a lobbed shell. Ability skillshots get a bigger version or a
## team energy lance. Meshes and materials are cached statically; trails are world-space
## particles that are handed to the game on impact so the smoke hangs after the round is gone.
## The impact effect and sound for each style live in fx.gd (proj_impact).

const D = preload("res://scripts/data.gd")
const Steam = preload("res://scripts/steam.gd")
const TRACER_SHADER := preload("res://shaders/tracer.gdshader")
const FLARE_SHADER := preload("res://shaders/flare.gdshader")
const SPARK_SHADER := preload("res://shaders/spark.gdshader")
const MOLTEN_SHADER := preload("res://shaders/molten.gdshader")
const SMOKE_SHADER := preload("res://shaders/smoke.gdshader")
const FIRE_SHADER := preload("res://shaders/fire.gdshader")

const HERO_STYLES := {"longbow": "rocket", "tesla": "tesla", "ironclad": "cannonball", "zephyr": "harpoon",
	"salve": "syringe", "bellows": "slag", "deadeye": "tracer", "rattler": "tracer"}
## Linear ability shots that reuse the hero's own round, scaled up. Everyone else fires a lance.
const SKILL_STYLES := {"tesla": "tesla", "zephyr": "harpoon", "hound": "harpoon", "rattler": "tracer", "tinker": "tracer"}
const STYLES := ["bolt", "minion", "shell", "tesla", "cannonball", "harpoon", "syringe", "slag", "tracer", "rocket", "lance"]

var game: Node
var src = null
var team := 0
var target = null
var dmg := 0.0
var dtype := 0
var speed := 40.0
var homing := true
var is_ability := false
var dir := Vector3.FORWARD
var range_left := 0.0
var width := 1.0
var pierce := false
var explode := 0.0
var hits := {}
var col := Color.WHITE
var mesh: MeshInstance3D
var light: OmniLight3D
var trail: GPUParticles3D
var rocket := false
var vel := Vector3.ZERO
var age := 0.0
var splash := 0.0           # homing rockets: small AoE on impact (0 = single target)
var splash_frac := 0.35     # share of the hit that bystanders take
var rocket_scale := 1.0
var visual_only := false   # barrage rockets: damage is applied by the impact timer
var on_hit: Callable       # optional: called with the unit a linear skillshot hits (Seeker Hook)
var ignore_structures := false

var style := "bolt"
var big := false
var lob := 0.0             # arc height for lobbed rounds (0 = straight)
var vis: Node3D            # style visuals (replaced by make_rocket)
var trails: Array = []     # world-space particle trails, released on impact
var _pending_trails: Array = []   # [kind, colour, offset, scale] built on the first tick
var _arcs: Array = []      # tesla: crackling arc streaks re-struck every few frames
var _arc_t := 0.0
var _spin: Node3D
var _spin_axis := Vector3.FORWARD
var _spin_rate := 0.0
var _start := Vector3.ZERO
var _f := 0.0
var _prev := Vector3.ZERO

static var _mats := {}
static var _sphere: SphereMesh
static var _smoke_mesh: QuadMesh
static var _res := {}


static func style_for(s) -> String:
	if s == null or not is_instance_valid(s):
		return "bolt"
	match int(s.kind):
		0:
			return String(HERO_STYLES.get(String(s.hero_id), "bolt"))
		1:
			return "shell" if s.get("mtype") == "siege" else "minion"
		2:
			return "rocket"
	return "bolt"


static func skill_style_for(s) -> String:
	if s == null or not is_instance_valid(s) or int(s.kind) != 0:
		return "lance"
	return String(SKILL_STYLES.get(String(s.hero_id), "lance"))


func setup(g: Node, s, c: Color, big_: bool) -> void:
	game = g
	src = s
	team = s.team
	col = c
	big = big_
	if _sphere == null:
		_sphere = SphereMesh.new()
		_sphere.radius = 0.5
		_sphere.height = 1.0
		_sphere.radial_segments = 10
		_sphere.rings = 6
	mesh = MeshInstance3D.new()
	mesh.mesh = _sphere
	var key := col.to_html()
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = col.lightened(0.6)
		m.emission_enabled = true
		m.emission = col
		m.emission_energy_multiplier = 6.0
		_mats[key] = m
	mesh.material_override = _mats[key]
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh.scale = Vector3(0.35, 0.35, 1.1) if not big else Vector3(0.9, 0.9, 2.2)
	add_child(mesh)
	if big:
		light = OmniLight3D.new()
		light.light_color = col
		light.light_energy = 3.0
		light.omni_range = 7.0
		add_child(light)


# =============================================================================================
# Shared resources
# =============================================================================================

static func _quad() -> QuadMesh:
	if not _res.has("quad"):
		var q := QuadMesh.new()
		q.size = Vector2(1, 1)
		_res["quad"] = q
	return _res["quad"]


static func _shader_mat(key: String) -> Material:
	if _res.has("m:" + key):
		return _res["m:" + key]
	var m: Material
	match key:
		"tracer":
			var sm := ShaderMaterial.new()
			sm.shader = TRACER_SHADER
			m = sm
		"arc":
			var sm := ShaderMaterial.new()
			sm.shader = TRACER_SHADER
			sm.set_shader_parameter("jag", 0.42)
			sm.set_shader_parameter("thickness", 0.16)
			sm.set_shader_parameter("tail_power", 0.4)
			m = sm
		"flare":
			var sm := ShaderMaterial.new()
			sm.shader = FLARE_SHADER
			m = sm
		"molten":
			var sm := ShaderMaterial.new()
			sm.shader = MOLTEN_SHADER
			m = sm
		"glass":
			var g := StandardMaterial3D.new()
			g.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			g.albedo_color = Color(0.75, 0.95, 0.85, 0.28)
			g.roughness = 0.05
			g.metallic_specular = 1.0
			g.rim_enabled = true
			g.rim = 1.0
			g.rim_tint = 0.2
			m = g
		"fluid":
			var f := StandardMaterial3D.new()
			f.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			f.albedo_color = Color(0.45, 1.0, 0.35)
			f.emission_enabled = true
			f.emission = Color(0.3, 1.0, 0.3)
			f.emission_energy_multiplier = 4.0
			m = f
		"steel":
			m = Steam.steel_mat()
	_res["m:" + key] = m
	return m


static func _cyl_mesh(r: float, h: float, segs: int = 8, r_top: float = -1.0) -> CylinderMesh:
	var key := "cyl:%.3f:%.3f:%d:%.3f" % [r, h, segs, r_top]
	if not _res.has(key):
		var c := CylinderMesh.new()
		c.top_radius = r if r_top < 0.0 else r_top
		c.bottom_radius = r
		c.height = h
		c.radial_segments = segs
		c.rings = 1
		_res[key] = c
	return _res[key]


static func _sph_mesh(r: float, segs: int = 12) -> SphereMesh:
	var key := "sph:%.3f:%d" % [r, segs]
	if not _res.has(key):
		var s := SphereMesh.new()
		s.radius = r
		s.height = r * 2.0
		s.radial_segments = segs
		s.rings = maxi(4, segs / 2)
		_res[key] = s
	return _res[key]


static func _box_mesh(sz: Vector3) -> BoxMesh:
	var key := "box:%s" % str(sz)
	if not _res.has(key):
		var b := BoxMesh.new()
		b.size = sz
		_res[key] = b
	return _res[key]


static func _pmesh(key: String) -> Mesh:
	if _res.has("pm:" + key):
		return _res["pm:" + key]
	var q := QuadMesh.new()
	var sm := ShaderMaterial.new()
	match key:
		"smoke":
			q.size = Vector2(1.0, 1.0)
			sm.shader = SMOKE_SHADER
		"fire":
			q.size = Vector2(0.55, 0.55)
			sm.shader = FIRE_SHADER
		"spark":
			q.size = Vector2(0.06, 0.4)
			sm.shader = SPARK_SHADER
		_:
			q.size = Vector2(0.3, 0.3)
			sm.shader = FLARE_SHADER
	q.material = sm
	_res["pm:" + key] = q
	return q


static func _ramp(cols: Array) -> GradientTexture1D:
	var g := Gradient.new()
	g.set_color(0, cols[0])
	g.set_color(1, cols[cols.size() - 1])
	for i in range(1, cols.size() - 1):
		g.add_point(float(i) / (cols.size() - 1), cols[i])
	var gt := GradientTexture1D.new()
	gt.gradient = g
	return gt


static func _curve(a: float, b: float) -> CurveTexture:
	var c := Curve.new()
	c.add_point(Vector2(0, a))
	c.add_point(Vector2(1, b))
	var ct := CurveTexture.new()
	ct.curve = c
	return ct


## Cached process material for a trail kind (colour-keyed for team-tinted kinds).
static func _trail_pm(kind: String, c: Color, sc: float) -> ParticleProcessMaterial:
	var key := "tp:%s:%s:%.2f" % [kind, c.to_html(), sc]
	if _res.has(key):
		return _res[key]
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, 0, 1)
	match kind:
		"smoke":
			pm.spread = 14.0
			pm.initial_velocity_min = 0.3
			pm.initial_velocity_max = 1.0
			pm.gravity = Vector3(0, 0.7, 0)
			pm.scale_min = 0.35 * sc
			pm.scale_max = 0.6 * sc
			pm.scale_curve = _curve(0.6, 2.2)
			pm.color_ramp = _ramp([Color(1.0, 0.72, 0.4, 0.75), Color(0.55, 0.5, 0.46, 0.55), Color(0.45, 0.43, 0.41, 0.0)])
		"dust":
			pm.spread = 20.0
			pm.initial_velocity_min = 0.2
			pm.initial_velocity_max = 0.7
			pm.gravity = Vector3(0, 0.5, 0)
			pm.scale_min = 0.3 * sc
			pm.scale_max = 0.5 * sc
			pm.scale_curve = _curve(0.5, 1.8)
			pm.color_ramp = _ramp([Color(0.55, 0.5, 0.45, 0.6), Color(0.4, 0.38, 0.36, 0.35), Color(0.35, 0.33, 0.32, 0.0)])
		"ember":
			pm.spread = 30.0
			pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
			pm.emission_sphere_radius = 0.18 * sc
			pm.initial_velocity_min = 0.4
			pm.initial_velocity_max = 1.8
			pm.gravity = Vector3(0, -2.5, 0)
			pm.scale_min = 0.6 * sc
			pm.scale_max = 1.2 * sc
			pm.scale_curve = _curve(1.0, 0.15)
			pm.color_ramp = _ramp([Color(1.0, 0.9, 0.55, 1.0), Color(1.0, 0.45, 0.08, 0.85), Color(0.5, 0.08, 0.02, 0.0)])
		"drip":
			pm.spread = 70.0
			pm.initial_velocity_min = 0.3
			pm.initial_velocity_max = 1.4
			pm.gravity = Vector3(0, -9.0, 0)
			pm.scale_min = 0.5 * sc
			pm.scale_max = 1.0 * sc
			pm.scale_curve = _curve(1.0, 0.3)
			pm.color_ramp = _ramp([Color(0.6, 1.0, 0.5, 1.0), Color(0.25, 0.9, 0.3, 0.7), Color(0.1, 0.6, 0.15, 0.0)])
		"spark":
			pm.spread = 180.0
			pm.initial_velocity_min = 1.5
			pm.initial_velocity_max = 5.0
			pm.gravity = Vector3(0, -4.0, 0)
			pm.damping_min = 2.0
			pm.damping_max = 4.0
			pm.scale_min = 0.6 * sc
			pm.scale_max = 1.3 * sc
			pm.color_ramp = _ramp([Color(1, 1, 1, 1), c.lightened(0.2), Color(c.r, c.g, c.b, 0.0)])
		"glow":
			pm.spread = 10.0
			pm.initial_velocity_min = 0.0
			pm.initial_velocity_max = 0.3
			pm.gravity = Vector3.ZERO
			pm.scale_min = 1.6 * sc
			pm.scale_max = 2.4 * sc
			pm.scale_curve = _curve(1.0, 0.1)
			pm.color_ramp = _ramp([Color(c.r, c.g, c.b, 0.9), Color(c.r, c.g, c.b, 0.0)])
	_res[key] = pm
	return pm


const TRAIL_SPECS := {
	# kind: [draw mesh, amount, lifetime, align to velocity]
	"smoke": ["smoke", 28, 0.8, false],
	"dust": ["smoke", 14, 0.6, false],
	"ember": ["fire", 30, 0.45, false],
	"drip": ["flare", 16, 0.5, false],
	"spark": ["spark", 22, 0.3, true],
	"glow": ["flare", 24, 0.22, false],
}


func _make_trail(kind: String, c: Color, offset: Vector3, sc: float) -> GPUParticles3D:
	var spec: Array = TRAIL_SPECS[kind]
	var p := GPUParticles3D.new()
	p.amount = int(spec[1] * (1.6 if big else 1.0))
	p.lifetime = float(spec[2]) * (1.3 if big else 1.0)
	p.local_coords = false
	p.draw_pass_1 = _pmesh(String(spec[0]))
	p.process_material = _trail_pm(kind, c, sc)
	if bool(spec[3]):
		p.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Z_BILLBOARD_Y_TO_VELOCITY
	p.position = offset
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-30, -10, -30), Vector3(60, 30, 60))
	add_child(p)
	trails.append(p)
	return p


func _trail(kind: String, c: Color, offset: Vector3 = Vector3(0, 0, 0.3), sc: float = 1.0) -> void:
	_pending_trails.append([kind, c, offset, sc])


# =============================================================================================
# Style visuals
# =============================================================================================

func _streak(parent: Node3D, length: float, w: float, c: Color, e: float, arc: bool = false) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = _quad()
	mi.material_override = _shader_mat("arc" if arc else "tracer")
	mi.scale = Vector3(w, w, length)
	mi.set_instance_shader_parameter("tint", c)
	mi.set_instance_shader_parameter("energy", e)
	mi.set_instance_shader_parameter("seed", randf() * 10.0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = length + 2.0
	parent.add_child(mi)
	return mi


func _flare(parent: Node3D, size: float, c: Color, e: float, rays: float = 0.0, pos: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = _quad()
	mi.material_override = _shader_mat("flare")
	mi.scale = Vector3.ONE * size
	mi.position = pos
	mi.set_instance_shader_parameter("tint", c)
	mi.set_instance_shader_parameter("energy", e)
	mi.set_instance_shader_parameter("rays", rays)
	mi.set_instance_shader_parameter("spin", randf() * TAU)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func _part(parent: Node3D, m: Mesh, mat: Material, pos: Vector3, rot: Vector3 = Vector3.ZERO, sc: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	mi.scale = sc
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func _light(c: Color, e: float, r: float) -> void:
	if light == null:
		light = OmniLight3D.new()
		add_child(light)
	light.light_color = c
	light.light_energy = e
	light.omni_range = r
	light.shadow_enabled = false


## Build the visuals for a style. Call after setup() and after the node has been positioned.
func apply_style(st: String) -> void:
	style = st
	if vis:
		vis.queue_free()
	vis = Node3D.new()
	vis.name = "Vis"
	add_child(vis)
	mesh.visible = false
	var tc := col                       # team colour (already lightened by the caller)
	var k := 2.0 if big else 1.0
	if light and not big:
		light.queue_free()
		light = null
	match st:
		"minion":
			_streak(vis, 1.5, 0.32, tc, 4.0)
			_flare(vis, 0.85, tc, 3.0)
		"bolt":
			_streak(vis, 2.2, 0.4, tc, 4.5)
			_flare(vis, 1.1, tc, 3.5)
		"tracer":
			# Hot rifle round: long thin white-gold streak, a faint team edge.
			var hot := Color(1.0, 0.78, 0.45).lerp(tc, 0.2)
			_streak(vis, 7.0 * k, 0.2 * k, hot, 7.0)
			_streak(vis, 3.0 * k, 0.55 * k, tc, 1.6)
			_flare(vis, 0.7 * k, Color(1.0, 0.85, 0.6), 4.0)
		"tesla":
			# Crackling arc orb: white-hot core, team halo, jagged arcs re-struck every few frames.
			_flare(vis, 1.5 * k, tc, 4.0, 4.0)
			_flare(vis, 0.6 * k, Color(0.9, 0.95, 1.0), 5.0)
			_streak(vis, 2.6 * k, 0.6 * k, tc, 2.5)
			for i in (5 if big else 3):
				_arcs.append(_streak(vis, 1.0, 1.0, tc.lightened(0.35), 6.0, true))
			_restrike()
			_trail("spark", tc, Vector3(0, 0, 0.2), k)
			_light(tc, 2.0 * k, 4.0 * k)
		"cannonball":
			_spin = Node3D.new()
			vis.add_child(_spin)
			_spin_axis = Vector3.RIGHT
			_spin_rate = 14.0
			_part(_spin, _sph_mesh(0.34, 14), Steam.iron(), Vector3.ZERO)
			_part(_spin, _cyl_mesh(0.62, 0.14, 14), Steam.brass(), Vector3.ZERO)
			_part(_spin, _cyl_mesh(0.12, 0.28, 6), Steam.copper(), Vector3(0, 0.58, 0))
			_flare(vis, 0.55, Color(1.0, 0.55, 0.2), 3.0, 0.0, Vector3(0, 0.3, 0.25))
			_streak(vis, 1.6, 0.5, Color(1.0, 0.6, 0.3), 0.8)
			_trail("smoke", Color.WHITE, Vector3(0, 0, 0.35), 1.0)
			lob = 1.4
		"shell":
			_spin = Node3D.new()
			vis.add_child(_spin)
			_spin_axis = Vector3.RIGHT
			_spin_rate = 10.0
			_part(_spin, _sph_mesh(0.3, 12), Steam.iron(), Vector3.ZERO, Vector3.ZERO, Vector3(1.7, 1.7, 2.1))
			_part(_spin, _cyl_mesh(0.54, 0.12, 12), Steam.brass(), Vector3.ZERO, Vector3(PI * 0.5, 0, 0))
			_flare(vis, 0.7, Color(1.0, 0.55, 0.18), 4.0, 4.0, Vector3(0, 0.2, 0.2))
			_trail("dust", Color.WHITE, Vector3(0, 0, 0.3), 1.0)
			lob = 4.0
		"harpoon":
			var h := Node3D.new()
			h.scale = Vector3.ONE * (2.6 * k)
			vis.add_child(h)
			var shaft := _part(h, _cyl_mesh(0.045, 1.4, 6), Steam.brass(), Vector3(0, 0, 0.05))
			shaft.rotation.x = PI * 0.5
			var head := _part(h, _cyl_mesh(0.11, 0.38, 6, 0.0), _shader_mat("steel"), Vector3(0, 0, -0.84))
			head.rotation.x = -PI * 0.5
			for sgn in [-1.0, 1.0]:
				_part(h, _box_mesh(Vector3(0.03, 0.03, 0.26)), _shader_mat("steel"), Vector3(0.1 * sgn, 0, -0.6), Vector3(0, -0.6 * sgn, 0))
			_part(h, _cyl_mesh(0.065, 0.1, 6), Steam.copper(), Vector3(0, 0, -0.62), Vector3(PI * 0.5, 0, 0))
			var fcol: Color = D.TEAM_COLORS[team] if team < 2 else tc
			var fl := Steam.metal(fcol, 0.0, 0.3)
			for i in 3:
				var a := TAU * i / 3.0
				_part(h, _box_mesh(Vector3(0.02, 0.2, 0.32)), fl, Vector3(sin(a) * 0.1, cos(a) * 0.1, 0.62), Vector3(0, 0, -a))
			# Cable streak behind it and a hot glint on the barb.
			_streak(vis, 3.2 * k, 0.16 * k, Color(0.85, 0.8, 0.7).lerp(tc, 0.4), 2.2)
			_flare(vis, 0.6 * k, tc, 3.0, 0.0, Vector3(0, 0, -1.25 * k))
		"syringe":
			var sy := Node3D.new()
			sy.scale = Vector3.ONE * 2.8
			vis.add_child(sy)
			var barrel := _part(sy, _cyl_mesh(0.1, 0.62, 10), _shader_mat("glass"), Vector3.ZERO)
			barrel.rotation.x = PI * 0.5
			var fluid := _part(sy, _cyl_mesh(0.075, 0.5, 8), _shader_mat("fluid"), Vector3(0, 0, -0.02))
			fluid.rotation.x = PI * 0.5
			for z in [-0.32, 0.32]:
				_part(sy, _cyl_mesh(0.11, 0.05, 10), Steam.brass(), Vector3(0, 0, z), Vector3(PI * 0.5, 0, 0))
			_part(sy, _cyl_mesh(0.02, 0.3, 4), _shader_mat("steel"), Vector3(0, 0, -0.48), Vector3(PI * 0.5, 0, 0))
			_part(sy, _box_mesh(Vector3(0.26, 0.04, 0.04)), Steam.brass(), Vector3(0, 0, 0.44))
			_part(sy, _cyl_mesh(0.018, 0.12, 4), Steam.brass(), Vector3(0, 0, 0.39), Vector3(PI * 0.5, 0, 0))
			_flare(vis, 1.1, Color(0.35, 1.0, 0.4), 2.5)
			_streak(vis, 1.8, 0.35, Color(0.3, 1.0, 0.35), 2.5)
			_trail("drip", Color.WHITE, Vector3(0, 0, 0.3), 1.0)
		"slag":
			_spin = Node3D.new()
			vis.add_child(_spin)
			_spin_axis = Vector3(1, 0.4, 0).normalized()
			_spin_rate = 7.0
			_part(_spin, _sph_mesh(0.7, 14), _shader_mat("molten"), Vector3.ZERO, Vector3.ZERO, Vector3(1, 0.85, 1.1))
			_part(_spin, _sph_mesh(0.34, 8), _shader_mat("molten"), Vector3(0.22, 0.12, 0.18))
			_flare(vis, 1.9, Color(1.0, 0.45, 0.1), 2.2)
			_streak(vis, 1.8, 0.7, Color(1.0, 0.45, 0.1), 2.0)
			_trail("ember", Color.WHITE, Vector3(0, 0, 0.25), 1.0)
			_trail("dust", Color.WHITE, Vector3(0, 0.1, 0.5), 0.8)
			_light(Color(1.0, 0.5, 0.15), 2.5, 4.5)
			lob = 1.0
		"lance":
			# Ability energy lance: long team-coloured beam with a rayed head and spark spray.
			_streak(vis, 6.0, 1.1, tc, 3.5)
			_streak(vis, 3.5, 0.35, Color(1.0, 0.95, 0.85), 4.0)
			_flare(vis, 2.6, tc, 3.5, 6.0)
			_flare(vis, 1.0, Color(1, 1, 1), 4.0)
			_trail("spark", tc, Vector3(0, 0, 0.6), 1.3)
			_light(tc, 4.0, 8.0)
		_:
			mesh.visible = true


## Tesla: re-strike the crackling arcs around the orb.
func _restrike() -> void:
	var k := 2.0 if big else 1.0
	for a in _arcs:
		var mi := a as MeshInstance3D
		var b := Basis.from_euler(Vector3(randf_range(-PI, PI), randf_range(-PI, PI), 0.0))
		mi.basis = b.scaled_local(Vector3(0.55 * k, 0.55 * k, randf_range(0.7, 1.4) * k))
		mi.set_instance_shader_parameter("seed", randf() * 10.0)


## Turn this projectile into a steam rocket: brass body, copper nose, iron fins, a flame and a
## smoke trail. launch_dir is the initial direction (rockets kick upward, then steer in).
func make_rocket(launch_dir: Vector3, sc: float = 1.0) -> void:
	rocket = true
	style = "rocket"
	rocket_scale = sc
	mesh.visible = false
	if vis:
		vis.queue_free()
		vis = null
	_arcs.clear()
	_pending_trails.clear()
	var body := Node3D.new()
	body.name = "Rocket"
	body.scale = Vector3.ONE * sc
	add_child(body)
	var tube := Steam.cyl(body, 0.16, 0.9, Vector3.ZERO, Steam.brass(), 8)
	tube.rotation.x = PI * 0.5
	var nose := Steam.cyl(body, 0.16, 0.35, Vector3(0, 0, -0.62), Steam.copper(), 8, 0.0)
	nose.rotation.x = -PI * 0.5
	Steam.band(body, 0.17, Vector3(0, 0, -0.2), Steam.iron(), 0.06).rotation.x = PI * 0.5
	Steam.band(body, 0.17, Vector3(0, 0, 0.3), Steam.copper(), 0.05).rotation.x = PI * 0.5
	for k in 4:
		var fin := Steam.box(body, Vector3(0.03, 0.34, 0.28), Vector3(0, 0, 0.4), Steam.iron())
		fin.rotation.z = k * PI * 0.5
		fin.position = Vector3(sin(k * PI * 0.5) * 0.17, cos(k * PI * 0.5) * 0.17, 0.4)
	for mi in body.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Exhaust: a white-hot nozzle glow, a flame tongue and a team-tinted shimmer.
	_flare(body, 1.1, Color(1.0, 0.6, 0.22), 4.0, 4.0, Vector3(0, 0, 0.62))
	_streak(body, 1.6, 0.5, Color(1.0, 0.55, 0.2), 5.0).position = Vector3(0, 0, 0.55)
	_streak(body, 2.4, 0.3, col, 1.5).position = Vector3(0, 0, 0.6)
	if light == null:
		light = OmniLight3D.new()
		add_child(light)
	light.light_color = Color(1.0, 0.6, 0.25)
	light.light_energy = 4.0 * sc
	light.omni_range = 5.0 * sc
	light.position = Vector3(0, 0, 0.7)
	light.shadow_enabled = false
	# Smoke trail left in world space.
	if _smoke_mesh == null:
		_smoke_mesh = QuadMesh.new()
		_smoke_mesh.size = Vector2(1.3, 1.3)
		var sm := ShaderMaterial.new()
		sm.shader = SMOKE_SHADER
		_smoke_mesh.material = sm
	var pkey := "rocket_pm:%.2f" % sc
	if not _res.has(pkey):
		var pm := ParticleProcessMaterial.new()
		pm.direction = Vector3(0, 0, 1)
		pm.spread = 12.0
		pm.initial_velocity_min = 0.5
		pm.initial_velocity_max = 1.5
		pm.gravity = Vector3(0, 0.8, 0)
		pm.scale_min = 0.5 * sc
		pm.scale_max = 0.9 * sc
		pm.scale_curve = _curve(0.45, 2.4)
		pm.color_ramp = _ramp([Color(1.0, 0.78, 0.45, 0.85), Color(0.75, 0.55, 0.4, 0.6), Color(0.55, 0.52, 0.5, 0.4), Color(0.5, 0.48, 0.46, 0.0)])
		_res[pkey] = pm
	trail = GPUParticles3D.new()
	trail.amount = 90
	trail.lifetime = 1.1
	trail.local_coords = false
	trail.draw_pass_1 = _smoke_mesh
	trail.process_material = _res[pkey]
	trail.position = Vector3(0, 0, 0.6 * sc)
	trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	trail.visibility_aabb = AABB(Vector3(-40, -10, -40), Vector3(80, 30, 80))
	add_child(trail)
	trails.append(trail)
	vel = launch_dir.normalized() * speed * 0.6
	_orient(vel)


func _orient(v: Vector3) -> void:
	if v.length() > 0.01:
		look_at(global_position + v, Vector3.UP if absf(v.normalized().y) < 0.98 else Vector3.RIGHT)


## Hand the trails to the game so smoke/embers hang in the air after the round is gone.
func _release_trails() -> void:
	for p in trails:
		if not is_instance_valid(p):
			continue
		var t := p as GPUParticles3D
		t.emitting = false
		t.reparent(game, true)
		t.get_tree().create_timer(t.lifetime + 0.3).timeout.connect(t.queue_free)
	trails.clear()
	trail = null


func _rocket_hit(at: Vector3) -> void:
	game.fx.explosion(at, 0.9 * rocket_scale + splash * 0.3, Color(1.0, 0.6, 0.3))
	if game.fx.has_method("rocket_debris"):
		game.fx.rocket_debris(at, rocket_scale)
	_release_trails()


## Per-style hit effect + sound (fx.gd), then let the trails linger.
func _impact(at: Vector3, d: Vector3, landed: bool = true) -> void:
	if game.fx.has_method("proj_impact"):
		game.fx.proj_impact(style, at, col, big, d, landed)
	else:
		game.fx.melee_hit(at, col)
	_release_trails()


func _tick_visuals(delta: float) -> void:
	if not _pending_trails.is_empty():
		for t in _pending_trails:
			_make_trail(String(t[0]), t[1], t[2], float(t[3]))
		_pending_trails.clear()
	if not _arcs.is_empty():
		_arc_t -= delta
		if _arc_t <= 0.0:
			_arc_t = randf_range(0.03, 0.07)
			_restrike()
	if _spin:
		_spin.rotate(_spin_axis, _spin_rate * delta)


## Returns false when finished.
func tick(delta: float) -> bool:
	if age == 0.0:
		_start = global_position
		_prev = global_position
	age += delta
	_tick_visuals(delta)
	if rocket and homing:
		if target == null or not is_instance_valid(target) or not target.alive:
			_rocket_hit(global_position)
			return false
		var tp: Vector3 = target.global_position + Vector3(0, target.height * 0.55, 0)
		var to := tp - global_position
		var step := speed * delta
		if to.length() <= step + 0.6:
			if target.global_position.y > 2.6:
				_rocket_hit(global_position)
				return false
			game.deal_damage(src if is_instance_valid(src) else null, target, dmg, dtype, is_ability)
			if splash > 0.0:
				for o in game.nearby_units(tp, splash + 2.0):
					if o != target and o.team != team and o.alive and o.targetable() and o.team < 2 and o.kind != 3:
						if Vector2(o.global_position.x - tp.x, o.global_position.z - tp.z).length() <= splash:
							game.deal_damage(src if is_instance_valid(src) else null, o, dmg * splash_frac, dtype, is_ability)
			_rocket_hit(tp)
			return false
		# Missile steering: turn rate grows with age so it always connects.
		var turn := 4.0 + age * 22.0
		var desired := to.normalized() * speed
		vel = vel.lerp(desired, clampf(turn * delta, 0.0, 1.0))
		vel = vel.normalized() * minf(speed, vel.length() + speed * 3.0 * delta)
		global_position += vel * delta
		_orient(vel)
		return true
	if homing:
		if target == null or not is_instance_valid(target) or not target.alive:
			# Target gone: fizzle where we are instead of popping out of existence.
			_impact(global_position, -global_basis.z, false)
			return false
		var tp: Vector3 = target.global_position + Vector3(0, target.height * 0.55, 0)
		if lob > 0.0:
			# Lobbed round: ground progress towards the (moving) target plus a parabolic arc.
			var total := maxf(0.5, Vector2(tp.x - _start.x, tp.z - _start.z).length())
			_f = minf(1.0, _f + speed * delta / total)
			var h := lob * minf(1.0, total / 10.0)
			var pos := _start.lerp(tp, _f) + Vector3(0, h * 4.0 * _f * (1.0 - _f), 0)
			global_position = pos
			_orient(pos - _prev)
			_prev = pos
			if _f >= 1.0:
				game.deal_damage(src if is_instance_valid(src) else null, target, dmg, dtype, is_ability)
				_impact(tp, (tp - _start).normalized())
				return false
			return true
		var to := tp - global_position
		var step := speed * delta
		if to.length() <= step + 0.3:
			if target.global_position.y > 2.6:
				_impact(global_position, to.normalized(), false)
				return false
			game.deal_damage(src if is_instance_valid(src) else null, target, dmg, dtype, is_ability)
			_impact(tp, to.normalized())
			return false
		global_position += to.normalized() * step
		look_at(tp, Vector3.UP if absf(to.normalized().y) < 0.98 else Vector3.RIGHT)
		return true
	# Linear skillshot
	var step2 := speed * delta
	global_position += dir * step2
	if rocket:
		var side := Vector3(-dir.z, 0, dir.x)
		var wob := side * sin(age * 18.0) * 0.06 + Vector3(0, cos(age * 14.0) * 0.04, 0)
		global_position += wob
		_orient(dir + wob * 4.0)
	range_left -= step2
	for o in ([] if visual_only else game.nearby_units(global_position, width + 4.0)):
		if hits.has(o) or o.team == team or not o.alive or not o.targetable():
			continue
		if ignore_structures and o.kind == 2:
			continue
		if o.global_position.y > 2.6:
			continue
		var d := Vector2(o.global_position.x - global_position.x, o.global_position.z - global_position.z).length()
		if d <= width + o.radius:
			hits[o] = true
			if explode > 0.0:
				_detonate()
				return false
			game.deal_damage(src if is_instance_valid(src) else null, o, dmg, dtype, true)
			var hp: Vector3 = o.global_position + Vector3(0, 1.2, 0)
			if rocket:
				game.fx.explosion(hp, 1.0, col)
			elif game.fx.has_method("proj_impact"):
				game.fx.proj_impact(style, hp, col, true, dir, true)
			else:
				game.fx.explosion(hp, 1.0, col)
			if on_hit.is_valid():
				on_hit.call(o)
			if rocket and not pierce:
				_rocket_hit(hp)
			if not pierce:
				_release_trails()
				return false
	if range_left <= 0.0:
		if explode > 0.0:
			_detonate()
		elif rocket:
			_rocket_hit(global_position)
		else:
			_impact(global_position, dir, false)
		return false
	return true


func _detonate() -> void:
	var p := global_position
	p.y = 0
	for o in game.nearby_units(p, explode + 3.0):
		if o.team == team or not o.alive or not o.targetable():
			continue
		if Vector2(o.global_position.x - p.x, o.global_position.z - p.z).length() <= explode + o.radius:
			game.deal_damage(src if is_instance_valid(src) else null, o, dmg, dtype, true)
	game.fx.explosion(global_position, explode * 0.8, Color(1.0, 0.6, 0.3) if rocket else col)
	game.fx.shockwave(p, explode, col)
	if rocket:
		_rocket_hit(global_position)
	else:
		if game.fx.has_method("proj_impact"):
			game.fx.proj_impact(style, global_position, col, true, dir, true)
		_release_trails()
