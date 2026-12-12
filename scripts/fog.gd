extends Node3D
## Fog of war. A SubViewport paints soft white discs for every allied seer; a full-screen pass
## darkens everything outside them. Gameplay visibility itself is computed in main.gd.

const FOG_SHADER := preload("res://shaders/fog_of_war.gdshader")
const MAP_HALF := 120.0
const RES := 256

var game: Node
var viewport: SubViewport
var quad: MeshInstance3D
var _eyes: Array[Sprite2D] = []
var _disc: Texture2D
var _enabled := false


func _ready() -> void:
	viewport = SubViewport.new()
	viewport.size = Vector2i(RES, RES)
	viewport.transparent_bg = false
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	viewport.disable_3d = true
	add_child(viewport)
	var bg := ColorRect.new()
	bg.color = Color.BLACK
	bg.size = Vector2(RES, RES)
	viewport.add_child(bg)
	_disc = _make_disc()
	quad = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(2, 2)
	quad.mesh = q
	var m := ShaderMaterial.new()
	m.shader = FOG_SHADER
	m.set_shader_parameter("vision_tex", viewport.get_texture())
	m.set_shader_parameter("map_half", MAP_HALF)
	quad.material_override = m
	quad.extra_cull_margin = 16384.0
	quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	quad.visible = false
	add_child(quad)


func _make_disc() -> Texture2D:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.add_point(0.7, Color(1, 1, 1, 1))
	g.set_color(g.get_point_count() - 1, Color(1, 1, 1, 0))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = 64
	t.height = 64
	return t


func enable(_team: int) -> void:
	_enabled = true
	quad.visible = true


func update_vision(seers: Array) -> void:
	if not _enabled:
		return
	while _eyes.size() < seers.size():
		var s := Sprite2D.new()
		s.texture = _disc
		viewport.add_child(s)
		_eyes.append(s)
	var px_per_unit := RES / (2.0 * MAP_HALF)
	for i in _eyes.size():
		var e := _eyes[i]
		if i >= seers.size():
			e.visible = false
			continue
		var s = seers[i]
		var p: Vector2
		var r: float
		if s is Dictionary:
			p = s.p
			r = s.r
		else:
			p = s.flat_pos()
			r = s.sight
		e.visible = true
		e.position = (p + Vector2(MAP_HALF, MAP_HALF)) * px_per_unit
		var diameter_px := r * 2.0 * px_per_unit * 1.12
		e.scale = Vector2.ONE * diameter_px / 64.0
