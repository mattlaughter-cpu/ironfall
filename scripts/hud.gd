extends CanvasLayer
## Full HUD: hero select, ability bar (cooldowns, ranks, level-up), stats, items, health bars
## over units, minimap, platform-upgrade shop, scoreboard, kill feed, announcements, aim indicators.

const D = preload("res://scripts/data.gd")
const Unit = preload("res://scripts/unit.gd")
const Abilities = preload("res://scripts/abilities.gd")
const RING_SHADER := preload("res://shaders/ring.gdshader")
const SHOT_SHADER := preload("res://shaders/aim_shot.gdshader")
const CONE_SHADER := preload("res://shaders/aim_cone.gdshader")

const C_PANEL := Color(0.085, 0.06, 0.04, 0.93)
const C_EDGE := Color(0.82, 0.62, 0.32, 0.75)
const C_GOLD := Color(1.0, 0.82, 0.35)
const C_TEXT := Color(0.93, 0.88, 0.8)
const C_DIM := Color(0.66, 0.6, 0.52)
const SLOT_COLORS := {"Q": Color(0.35, 0.7, 1.0), "W": Color(0.4, 1.0, 0.6), "E": Color(1.0, 0.75, 0.3), "R": Color(1.0, 0.35, 0.35)}

var game: Node
var font: Font
var serif: Font
var root: Control
var bars: Control
var top_label: Label
var clock_label: Label
var announce_label: Label
var capture_label: Label
var capture_panel: PanelContainer
var capture_status: Label
var capture_bar: Control
var _cap := {"p0": 0.0, "p1": 0.0, "edge": Color(0.9, 0.75, 0.35), "mine": 0}
var gate_timer_label: Label
var toast_label: Label
var feed: VBoxContainer
var bottom: Control
var portrait_img: TextureRect
var portrait_name: Label
var level_label: Label
var xp_bar: ProgressBar
var hp_bar: ProgressBar
var hp_text: Label
var en_bar: ProgressBar
var en_text: Label
var stats_label: Label
var gold_label: Label
var ability_boxes := {}
var item_boxes: Array = []
var minimap: Control
var minimap_tex: TextureRect
var minimap_panel: PanelContainer
var ward_button: Button
var _mm_hover := false
var _mm_scale := 1.0
const MM_HOVER_SCALE := 1.4
var shop: PanelContainer
var shop_list: GridContainer
var shop_info: Label
var scoreboard: PanelContainer
var score_text: RichTextLabel
var _score_title: Label
var _score_clock: Label
var _score_blue: VBoxContainer
var _score_red: VBoxContainer
var select_screen: Control
var _hero_scroll: ScrollContainer
var over_screen: Control
var menu: Control
var pause_label: Label
var death_label: Label
var recall_plate: RecallPlate
var recall_button: Button
var tooltip: PanelContainer
var tooltip_label: RichTextLabel
var buff_label: Label
var buff_win: PanelContainer
var buff_box: HBoxContainer
var _buff_chips := {}   # id -> {chip, timer, tip}

var aim_range: MeshInstance3D
var aim_area: MeshInstance3D
var aim_line: MeshInstance3D
var aim_cone: MeshInstance3D
var _aim_slot := ""
var _aim_shot_mat: ShaderMaterial
var _aim_cone_mat: ShaderMaterial
var _announce_t := 0.0
var _toast_t := 0.0
var _mm_vp: SubViewport
var _mm_cam: Camera3D


func _ready() -> void:
	layer = 10
	var sf := SystemFont.new()
	sf.font_names = PackedStringArray(["Rajdhani", "Oxanium", "Exo 2", "Inter", "Noto Sans", "DejaVu Sans"])
	sf.font_weight = 600
	font = sf
	var ss := SystemFont.new()
	ss.font_names = PackedStringArray(["Noto Serif", "Liberation Serif", "DejaVu Serif"])
	ss.font_weight = 700
	serif = ss
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	var th := Theme.new()
	th.default_font = font
	th.default_font_size = 16
	root.theme = th
	bars = BarsLayer.new()
	bars.hud = self
	bars.set_anchors_preset(Control.PRESET_FULL_RECT)
	bars.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(bars)
	_build_top()
	_build_bottom()
	_build_minimap()
	_build_shop()
	_build_scoreboard()
	_build_messages()
	_build_tooltip()
	_build_menu()
	_build_aim()
	_set_ingame_visible(false)


# ---------------------------------------------------------------------------------------------
# Styling helpers
# ---------------------------------------------------------------------------------------------

func _style(bg: Color, edge: Color = C_EDGE, radius: int = 6, border: int = 1) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = edge
	s.set_border_width_all(border)
	s.set_corner_radius_all(radius)
	s.content_margin_left = 8
	s.content_margin_right = 8
	s.content_margin_top = 6
	s.content_margin_bottom = 6
	s.shadow_color = Color(0, 0, 0, 0.45)
	s.shadow_size = 6
	return s


## Anchor a control and place it by offsets from that anchor (Control.position ignores anchors).
func _anchor(c: Control, preset: int, off: Vector2) -> void:
	c.set_anchors_preset(preset)
	var sz := c.custom_minimum_size
	c.offset_left = off.x
	c.offset_top = off.y
	c.offset_right = off.x + sz.x
	c.offset_bottom = off.y + sz.y


func _panel(parent: Control) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _style(C_PANEL))
	parent.add_child(p)
	return p


func _label(parent: Node, text: String, size: int = 16, col: Color = C_TEXT) -> Label:
	var l := Label.new()
	l.text = text
	if size >= 22:
		l.add_theme_font_override("font", serif)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	l.add_theme_constant_override("outline_size", 4)
	parent.add_child(l)
	return l


func hero_portrait(id: String) -> Texture2D:
	if id == "":
		return null
	var p := "res://assets/ui/portraits/%s.png" % id
	return load(p) if ResourceLoader.exists(p) else null


func _hero_icon(parent: Node, id: String, size: Vector2, cover := true) -> TextureRect:
	var t := TextureRect.new()
	t.texture = hero_portrait(id)
	t.custom_minimum_size = size
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED if cover else TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(t)
	return t


func _bar(parent: Control, col: Color, h: float) -> ProgressBar:
	var b := ProgressBar.new()
	b.show_percentage = false
	b.custom_minimum_size = Vector2(0, h)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.02, 0.02, 0.03, 0.9)
	bg.set_corner_radius_all(3)
	bg.border_color = Color(0, 0, 0, 1)
	bg.set_border_width_all(1)
	var fg := StyleBoxFlat.new()
	fg.bg_color = col
	fg.set_corner_radius_all(3)
	b.add_theme_stylebox_override("background", bg)
	b.add_theme_stylebox_override("fill", fg)
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(b)
	return b


func _button(parent: Control, text: String, cb: Callable, size: int = 18) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", size)
	b.add_theme_stylebox_override("normal", _style(Color(0.16, 0.11, 0.07, 0.95)))
	b.add_theme_stylebox_override("hover", _style(Color(0.2, 0.18, 0.12, 0.98), C_GOLD))
	b.add_theme_stylebox_override("pressed", _style(Color(0.28, 0.22, 0.1, 1.0), C_GOLD))
	b.add_theme_stylebox_override("disabled", _style(Color(0.08, 0.08, 0.09, 0.8), Color(0.3, 0.3, 0.3, 0.5)))
	b.add_theme_color_override("font_color", C_TEXT)
	b.add_theme_color_override("font_hover_color", C_GOLD)
	b.pressed.connect(cb)
	b.focus_mode = Control.FOCUS_NONE
	parent.add_child(b)
	return b


# ---------------------------------------------------------------------------------------------
# Build
# ---------------------------------------------------------------------------------------------

func _build_top() -> void:
	var p := _panel(root)
	_anchor(p, Control.PRESET_CENTER_TOP, Vector2(-150, 8))
	p.custom_minimum_size = Vector2(300, 0)
	p.name = "Top"
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 18)
	p.add_child(h)
	top_label = _label(h, "0  ⚔  0", 24)
	clock_label = _label(h, "00:00", 20, C_DIM)
	gate_timer_label = _label(root, "", 16, C_GOLD)
	_anchor(gate_timer_label, Control.PRESET_CENTER_TOP, Vector2(-280, 44))
	gate_timer_label.custom_minimum_size = Vector2(560, 0)
	gate_timer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	buff_label = _label(root, "", 15, C_GOLD)
	buff_label.visible = false
	# Buff window: one small chip per buff or status; hover a chip to read what it does.
	buff_win = PanelContainer.new()
	buff_win.add_theme_stylebox_override("panel", _style(Color(0.06, 0.045, 0.03, 0.82), C_EDGE, 5, 1))
	buff_win.position = Vector2(14, 12)
	buff_win.visible = false
	root.add_child(buff_win)
	var bm := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		bm.add_theme_constant_override("margin_" + side, 4)
	buff_win.add_child(bm)
	buff_box = HBoxContainer.new()
	buff_box.add_theme_constant_override("separation", 4)
	bm.add_child(buff_box)


func _build_bottom() -> void:
	bottom = _panel(root)
	bottom.name = "Bottom"
	bottom.grow_horizontal = Control.GROW_DIRECTION_BOTH
	bottom.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bottom.custom_minimum_size = Vector2(980, 150)
	_anchor(bottom, Control.PRESET_CENTER_BOTTOM, Vector2(-490, -158))
	bottom.mouse_filter = Control.MOUSE_FILTER_STOP
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 14)
	bottom.add_child(h)
	# Portrait / level / stats
	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(190, 0)
	h.add_child(left)
	var p_row := HBoxContainer.new()
	p_row.add_theme_constant_override("separation", 8)
	left.add_child(p_row)
	portrait_img = _hero_icon(p_row, "", Vector2(56, 56))
	var p_names := VBoxContainer.new()
	p_names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p_row.add_child(p_names)
	portrait_name = _label(p_names, "—", 22, C_GOLD)
	level_label = _label(left, "Level 1", 16)
	xp_bar = _bar(left, Color(0.6, 0.4, 1.0), 6)
	stats_label = _label(left, "", 13, C_DIM)
	# Abilities + bars
	var mid := VBoxContainer.new()
	mid.custom_minimum_size = Vector2(430, 0)
	mid.add_theme_constant_override("separation", 6)
	h.add_child(mid)
	var ab := HBoxContainer.new()
	ab.add_theme_constant_override("separation", 10)
	ab.alignment = BoxContainer.ALIGNMENT_CENTER
	mid.add_child(ab)
	for s in ["Q", "W", "E", "R"]:
		ability_boxes[s] = _ability_box(ab, s)
	var hpw := Control.new()
	hpw.custom_minimum_size = Vector2(0, 20)
	mid.add_child(hpw)
	hp_bar = _bar(hpw, Color(0.25, 0.85, 0.35), 20)
	hp_bar.set_anchors_preset(Control.PRESET_FULL_RECT)
	hp_text = _label(hpw, "", 14)
	hp_text.set_anchors_preset(Control.PRESET_FULL_RECT)
	hp_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var enw := Control.new()
	enw.custom_minimum_size = Vector2(0, 14)
	mid.add_child(enw)
	en_bar = _bar(enw, Color(0.25, 0.6, 1.0), 14)
	en_bar.set_anchors_preset(Control.PRESET_FULL_RECT)
	en_text = _label(enw, "", 12)
	en_text.set_anchors_preset(Control.PRESET_FULL_RECT)
	en_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	# Items + gold
	var right := VBoxContainer.new()
	right.custom_minimum_size = Vector2(300, 0)
	h.add_child(right)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	right.add_child(grid)
	for i in D.MAX_ITEMS:
		var slot := Button.new()
		slot.custom_minimum_size = Vector2(92, 40)
		slot.clip_text = true
		slot.add_theme_font_size_override("font_size", 12)
		slot.add_theme_stylebox_override("normal", _style(Color(0.12, 0.085, 0.055, 0.95), Color(0.55, 0.42, 0.25, 0.6), 4))
		slot.add_theme_stylebox_override("hover", _style(Color(0.16, 0.15, 0.12, 0.98), C_GOLD, 4))
		slot.focus_mode = Control.FOCUS_NONE
		var idx := i
		slot.pressed.connect(func(): _item_clicked(idx))
		slot.mouse_entered.connect(func(): _item_hover(idx))
		slot.mouse_exited.connect(_hide_tooltip)
		grid.add_child(slot)
		item_boxes.append(slot)
	var gh := HBoxContainer.new()
	right.add_child(gh)
	var scrap_icon := TextureRect.new()
	scrap_icon.texture = load("res://assets/ui/scrap.svg")
	scrap_icon.custom_minimum_size = Vector2(30, 30)
	scrap_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	scrap_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	scrap_icon.tooltip_text = "Scrap: earned from last hits, kills, assists, camps and turrets. Spend it in the shop (P)."
	scrap_icon.mouse_filter = Control.MOUSE_FILTER_PASS
	gh.add_child(scrap_icon)
	gold_label = _label(gh, "0", 22, C_GOLD)
	gold_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_button(gh, "SHOP (P)", toggle_shop, 14)
	recall_button = _button(gh, "B   RECALL", _recall_pressed, 14)
	recall_button.tooltip_text = "Channel for 6 seconds, then return to the pad. Moving, attacking or pressing B again cancels."
	ward_button = _button(gh, "WARD (G)", func(): game.begin_ward_aim(), 14)
	ward_button.tooltip_text = "Place a clockwork watch-lantern: reveals the area around it for 2½ min"
	death_label = _label(root, "", 34, Color(1, 0.4, 0.35))
	_anchor(death_label, Control.PRESET_CENTER, Vector2(-200, -80))
	death_label.custom_minimum_size = Vector2(400, 0)
	death_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	recall_plate = RecallPlate.new()
	root.add_child(recall_plate)
	_anchor(recall_plate, Control.PRESET_CENTER, Vector2(-150, -70))
	recall_plate.visible = false


func _recall_pressed() -> void:
	if game.player == null:
		return
	if game.player.recall_t >= 0.0:
		game.player.cancel_recall()
	else:
		game.player.start_recall()


func _ability_box(parent: Control, slot: String) -> Dictionary:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	parent.add_child(v)
	var plus := _button(v, "+", func(): _rank(slot), 16)
	plus.custom_minimum_size = Vector2(86, 22)
	var box := AbilityIcon.new()
	box.hud = self
	box.slot = slot
	box.custom_minimum_size = Vector2(86, 72)
	box.mouse_filter = Control.MOUSE_FILTER_STOP
	box.mouse_entered.connect(func(): _ability_hover(slot))
	box.mouse_exited.connect(_hide_tooltip)
	v.add_child(box)
	return {"plus": plus, "icon": box}


func _build_minimap() -> void:
	var p := _panel(root)
	p.name = "Minimap"
	minimap_panel = p
	p.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	p.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_anchor(p, Control.PRESET_BOTTOM_RIGHT, Vector2(-288, -288))
	p.custom_minimum_size = Vector2(280, 280)
	minimap = MinimapLayer.new()
	minimap.hud = self
	minimap.custom_minimum_size = Vector2(264, 264)
	minimap.mouse_filter = Control.MOUSE_FILTER_STOP
	minimap.mouse_entered.connect(func(): _mm_hover = true)
	minimap.mouse_exited.connect(func(): _mm_hover = false)
	minimap_tex = TextureRect.new()
	minimap_tex.set_anchors_preset(Control.PRESET_FULL_RECT)
	minimap_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	minimap_tex.stretch_mode = TextureRect.STRETCH_SCALE
	minimap_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	minimap_tex.show_behind_parent = true   # markers are drawn by the parent layer: keep them on top
	minimap_tex.modulate = Color(1.35, 1.35, 1.35)
	minimap.add_child(minimap_tex)
	p.add_child(minimap)
	# Render the map once from above for the minimap background.
	_mm_vp = SubViewport.new()
	_mm_vp.size = Vector2i(512, 512)
	_mm_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	_mm_vp.own_world_3d = false
	add_child(_mm_vp)
	_mm_cam = Camera3D.new()
	_mm_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	_mm_cam.size = 240.0
	_mm_cam.far = 400
	_mm_cam.position = Vector3(0, 200, 0)
	_mm_cam.rotation_degrees = Vector3(-90, 0, 0)
	_mm_vp.add_child(_mm_cam)
	minimap_tex.texture = _mm_vp.get_texture()


func _build_shop() -> void:
	shop = preload("res://scripts/shop_panel.gd").new()
	shop.name = "Shop"
	root.add_child(shop)
	shop.setup(self)
	_anchor(shop, Control.PRESET_CENTER, Vector2(-650, -390))
	shop.visible = false


func _build_scoreboard() -> void:
	scoreboard = _panel(root)
	scoreboard.custom_minimum_size = Vector2(1080, 560)
	_anchor(scoreboard, Control.PRESET_CENTER, Vector2(-540, -300))
	scoreboard.visible = false
	scoreboard.mouse_filter = Control.MOUSE_FILTER_STOP
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	scoreboard.add_child(v)
	var head := HBoxContainer.new()
	v.add_child(head)
	_score_title = _label(head, "SCOREBOARD", 26, C_GOLD)
	_score_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_score_clock = _label(head, "00:00", 22, C_TEXT)
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 12)
	cols.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(cols)
	_score_blue = _score_column(cols, 0)
	_score_red = _score_column(cols, 1)


func _score_column(parent: Control, team: int) -> VBoxContainer:
	var panel := PanelContainer.new()
	var col: Color = D.TEAM_COLORS[team]
	panel.add_theme_stylebox_override("panel", _style(Color(col.r, col.g, col.b, 0.12), col.lightened(0.15), 8, 2))
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.custom_minimum_size = Vector2(510, 0)
	parent.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	panel.add_child(box)
	var title := _label(box, "BLUE" if team == 0 else "RED", 18, col.lightened(0.35))
	title.name = "TeamTitle"
	var heads := HBoxContainer.new()
	box.add_child(heads)
	var pad := Control.new()
	pad.custom_minimum_size = Vector2(10, 0)
	heads.add_child(pad)
	for spec in [["", 44], ["HERO", 128], ["LV", 36], ["KDA", 78], ["CS", 40], ["SCRAP", 64]]:
		var title_text: String = spec[0]
		var title_w: float = spec[1]
		var hl := _label(heads, title_text, 12, C_DIM)
		hl.custom_minimum_size = Vector2(title_w, 0)
	_label(heads, "BUILD", 12, C_DIM)
	var rows := VBoxContainer.new()
	rows.name = "Rows"
	rows.add_theme_constant_override("separation", 3)
	box.add_child(rows)
	return box


func show_scoreboard(v: bool) -> void:
	scoreboard.visible = v
	if v:
		_fill_scoreboard()


func _fill_scoreboard() -> void:
	if scoreboard == null or not scoreboard.visible or game == null:
		return
	var secs := int(game.time)
	_score_clock.text = "%02d:%02d" % [secs / 60, secs % 60]
	var columns: Array = [_score_blue, _score_red]
	for t in [0, 1]:
		var box: VBoxContainer = columns[t]
		var title: Label = box.get_node("TeamTitle")
		title.text = "%s    %d kills" % ["BLUE" if t == 0 else "RED", game.team_kills[t]]
		var rows: VBoxContainer = box.get_node("Rows")
		for c in rows.get_children():
			c.free()
		for h in game.heroes:
			if h.team != t:
				continue
			rows.add_child(_score_row(h))


func _score_row(h) -> PanelContainer:
	var mine: bool = h.is_player
	var edge := C_GOLD if mine else Color(0.45, 0.34, 0.2, 0.55)
	var bg := Color(0.16, 0.11, 0.06, 0.95) if mine else Color(0.07, 0.05, 0.04, 0.72)
	var row := PanelContainer.new()
	row.add_theme_stylebox_override("panel", _style(bg, edge, 4, 2 if mine else 1))
	if not h.alive:
		row.modulate = Color(0.55, 0.52, 0.5)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 4)
	row.add_child(line)
	_hero_icon(line, h.hero_id, Vector2(40, 40))
	var name := _label(line, h.display_name, 15, C_GOLD if mine else C_TEXT)
	name.custom_minimum_size = Vector2(128, 0)
	name.clip_text = true
	var lv := _label(line, str(h.level), 14, C_TEXT)
	lv.custom_minimum_size = Vector2(36, 0)
	var kda := _label(line, "%d/%d/%d" % [h.kills, h.deaths, h.assists], 14, C_TEXT)
	kda.custom_minimum_size = Vector2(78, 0)
	var cs := _label(line, str(h.cs), 14, C_DIM)
	cs.custom_minimum_size = Vector2(40, 0)
	var scrap := _label(line, str(int(h.gold)), 14, C_GOLD)
	scrap.custom_minimum_size = Vector2(64, 0)
	var chips := HBoxContainer.new()
	chips.add_theme_constant_override("separation", 3)
	line.add_child(chips)
	var fam_col := {
		"plating": Color(0.75, 0.78, 0.85), "melee": Color(1.0, 0.5, 0.35), "ballistic": Color(1.0, 0.75, 0.3),
		"energy": Color(0.45, 0.75, 1.0), "servo": Color(0.85, 0.65, 0.4), "mobility": Color(0.6, 0.95, 0.85),
		"core": Color(0.85, 0.55, 1.0), "mend": Color(0.55, 0.95, 0.7), "consumable": Color(0.55, 0.85, 0.6),
	}
	for id in h.items:
		var it: Dictionary = D.ITEMS[id]
		var chip := Label.new()
		var short: String = it.name
		if short.length() > 10:
			short = short.substr(0, 9)
		chip.text = short
		chip.add_theme_font_size_override("font_size", 11)
		chip.add_theme_color_override("font_color", Color(0.12, 0.08, 0.05))
		var fc: Color = fam_col.get(it.family, C_GOLD)
		chip.add_theme_stylebox_override("normal", _style(fc, fc.darkened(0.3), 3))
		chips.add_child(chip)
	return row


var upgrade_popup

func _build_messages() -> void:
	upgrade_popup = preload("res://scripts/upgrade_popup.gd").new()
	upgrade_popup.setup(self)
	root.add_child(upgrade_popup)
	_anchor(upgrade_popup, Control.PRESET_CENTER_RIGHT, Vector2(-420, -230))
	announce_label = _label(root, "", 36, C_GOLD)
	_anchor(announce_label, Control.PRESET_CENTER_TOP, Vector2(-400, 110))
	announce_label.custom_minimum_size = Vector2(800, 0)
	announce_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	# Gate capture card: a bordered brass-and-iron panel with a title, a two-sided tug-of-war meter
	# (blue fills from the left, red from the right) and a status line.
	capture_panel = PanelContainer.new()
	capture_panel.visible = false
	capture_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	capture_panel.custom_minimum_size = Vector2(380, 0)
	capture_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	capture_panel.offset_left = -190
	capture_panel.offset_right = 190
	capture_panel.offset_top = 150
	root.add_child(capture_panel)
	var cm := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		cm.add_theme_constant_override("margin_" + side, 12 if side in ["left", "right"] else 8)
	capture_panel.add_child(cm)
	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", 5)
	cm.add_child(cv)
	capture_label = _label(cv, "", 22, C_GOLD)
	capture_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	capture_bar = Control.new()
	capture_bar.custom_minimum_size = Vector2(0, 20)
	capture_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	capture_bar.draw.connect(_draw_capture_bar)
	cv.add_child(capture_bar)
	capture_status = _label(cv, "", 15, C_TEXT)
	capture_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast_label = _label(root, "", 20, C_TEXT)
	_anchor(toast_label, Control.PRESET_CENTER_BOTTOM, Vector2(-300, -210))
	toast_label.custom_minimum_size = Vector2(600, 0)
	toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	feed = VBoxContainer.new()
	_anchor(feed, Control.PRESET_TOP_RIGHT, Vector2(-380, 70))
	feed.custom_minimum_size = Vector2(360, 0)
	feed.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(feed)


func _build_tooltip() -> void:
	tooltip = _panel(root)
	tooltip.visible = false
	tooltip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tooltip.custom_minimum_size = Vector2(340, 0)
	tooltip_label = RichTextLabel.new()
	tooltip_label.bbcode_enabled = true
	tooltip_label.fit_content = true
	tooltip_label.custom_minimum_size = Vector2(320, 0)
	tooltip_label.add_theme_font_override("normal_font", font)
	tooltip_label.add_theme_font_override("bold_font", font)
	tooltip_label.add_theme_font_size_override("normal_font_size", 15)
	tooltip_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tooltip.add_child(tooltip_label)


func _build_menu() -> void:
	menu = ColorRect.new()
	(menu as ColorRect).color = Color(0, 0, 0, 0.6)
	menu.set_anchors_preset(Control.PRESET_FULL_RECT)
	menu.visible = false
	menu.process_mode = Node.PROCESS_MODE_ALWAYS
	root.add_child(menu)
	pause_label = _label(menu, "PAUSED", 42, C_GOLD)
	pause_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_anchor(pause_label, Control.PRESET_CENTER_TOP, Vector2(-200, 60))
	pause_label.custom_minimum_size = Vector2(400, 0)
	pause_label.visible = false
	var p := _panel(menu)
	_anchor(p, Control.PRESET_CENTER, Vector2(-160, -120))
	p.custom_minimum_size = Vector2(320, 0)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	p.add_child(v)
	_label(v, "IRONFALL", 30, C_GOLD).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_button(v, "Resume", func():
		if game.get("paused"):
			game.toggle_pause()
		else:
			toggle_menu())
	_button(v, "Controls & Settings", func(): game.controls.open(true))
	_button(v, "Quit to desktop", func(): get_tree().quit())


func _build_aim() -> void:
	aim_range = _ring_mesh(Color(0.75, 0.82, 0.9, 0.42), 0.012, 0.0)
	aim_range.material_override.set_shader_parameter("dash", 18.0)
	aim_area = _ring_mesh(Color(1.0, 0.78, 0.32, 0.9), 0.045, 0.10)
	aim_line = _ground_quad(SHOT_SHADER)
	_aim_shot_mat = aim_line.material_override
	aim_cone = _ground_quad(CONE_SHADER)
	_aim_cone_mat = aim_cone.material_override
	for n in [aim_range, aim_area, aim_line, aim_cone]:
		n.visible = false
		game.add_child.call_deferred(n)


func _ground_quad(sh: Shader) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.orientation = PlaneMesh.FACE_Y
	q.size = Vector2(1, 1)
	mi.mesh = q
	var m := ShaderMaterial.new()
	m.shader = sh
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.top_level = true
	return mi


func _ring_mesh(col: Color, thick: float, fill: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.orientation = PlaneMesh.FACE_Y
	q.size = Vector2(2, 2)
	mi.mesh = q
	var m := ShaderMaterial.new()
	m.shader = RING_SHADER
	m.set_shader_parameter("color", col)
	m.set_shader_parameter("thickness", thick)
	m.set_shader_parameter("fill", fill)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.top_level = true
	return mi


# ---------------------------------------------------------------------------------------------
# Hero select / game over
# ---------------------------------------------------------------------------------------------

func show_hero_select() -> void:
	select_screen = ColorRect.new()
	(select_screen as ColorRect).color = Color(0.02, 0.02, 0.03, 0.55)
	select_screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	select_screen.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(select_screen)
	var pad := MarginContainer.new()
	pad.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right"]:
		pad.add_theme_constant_override("margin_" + side, 36)
	pad.add_theme_constant_override("margin_top", 18)
	pad.add_theme_constant_override("margin_bottom", 16)
	select_screen.add_child(pad)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	v.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pad.add_child(v)
	var t := _label(v, "IRONFALL", 52, C_GOLD)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var st := _label(v, "5v5 · three old tramways through a shattered steam city · choose your engine", 18, C_DIM)
	st.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var net_row := HBoxContainer.new()
	net_row.alignment = BoxContainer.ALIGNMENT_CENTER
	net_row.add_theme_constant_override("separation", 18)
	v.add_child(net_row)
	_label(net_row, "Play with friends:", 18, C_DIM)
	_button(net_row, "HOST ONLINE GAME", func(): game.open_lobby(true), 18).custom_minimum_size = Vector2(240, 38)
	_button(net_row, "JOIN A FRIEND", func(): game.open_lobby(false), 18).custom_minimum_size = Vector2(240, 38)
	_label(net_row, "(or pick a hero below to play solo against bots)", 15, C_DIM)
	var browse := HBoxContainer.new()
	browse.add_theme_constant_override("separation", 8)
	browse.size_flags_vertical = Control.SIZE_EXPAND_FILL
	browse.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(browse)
	_hero_scroll = ScrollContainer.new()
	_hero_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hero_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_hero_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_hero_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	browse.add_child(_hero_scroll)
	var h := GridContainer.new()
	var cols := 6 if D.HERO_ORDER.size() > 15 else (5 if D.HERO_ORDER.size() > 12 else 4)
	var compact := cols >= 5
	h.columns = cols
	h.add_theme_constant_override("h_separation", 10 if cols == 6 else 16)
	h.add_theme_constant_override("v_separation", 8)
	h.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hero_scroll.add_child(h)
	var nav := VBoxContainer.new()
	nav.add_theme_constant_override("separation", 6)
	nav.custom_minimum_size = Vector2(42, 0)
	nav.size_flags_vertical = Control.SIZE_EXPAND_FILL
	browse.add_child(nav)
	var up := _button(nav, "▲", func(): _page_heroes(-1), 18)
	up.custom_minimum_size = Vector2(42, 42)
	up.tooltip_text = "Previous row"
	var rail := Control.new()
	rail.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rail.custom_minimum_size = Vector2(22, 80)
	nav.add_child(rail)
	var bar: VScrollBar = _hero_scroll.get_v_scroll_bar()
	bar.get_parent().remove_child(bar)
	rail.add_child(bar)
	bar.set_anchors_preset(Control.PRESET_FULL_RECT)
	bar.offset_left = 2
	bar.offset_right = 0
	bar.offset_top = 0
	bar.offset_bottom = 0
	bar.visible = true
	_style_vscroll(bar)
	var dn := _button(nav, "▼", func(): _page_heroes(1), 18)
	dn.custom_minimum_size = Vector2(42, 42)
	dn.tooltip_text = "Next row"
	for id in D.HERO_ORDER:
		var spec: Dictionary = D.HEROES[id]
		var card := _panel(h)
		card.custom_minimum_size = Vector2(272, 318) if cols == 6 else (Vector2(308, 328) if cols == 5 else Vector2(400, 372))
		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", 2)
		card.add_child(cv)
		_hero_icon(cv, id, Vector2(0, 118 if compact else 140), false).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var nh := HBoxContainer.new()
		cv.add_child(nh)
		_label(nh, spec.name, 20 if compact else 24, C_GOLD).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var loco: String = {"tracks": "TRACKED", "gyro": "HOVER"}.get(spec.get("chassis", ""), "HUMANOID" if spec.get("rig", "") == "robot" else "WALKER")
		_label(nh, loco, 13, Color(0.6, 0.95, 0.85) if loco != "WALKER" else C_DIM)
		_label(cv, spec.title + " · " + D.FRAMES[spec.frame].name, 14, C_DIM)
		_label(cv, spec.role, 16)
		var desc := RichTextLabel.new()
		desc.bbcode_enabled = true
		desc.fit_content = true
		desc.custom_minimum_size = Vector2(222 if cols == 6 else (250 if cols == 5 else 280), 0)
		desc.add_theme_font_override("normal_font", font)
		desc.add_theme_font_size_override("normal_font_size", 13 if compact else 14)
		var txt := ""
		for s in ["Q", "W", "E", "R"]:
			var a: Dictionary = spec.abilities[s]
			txt += "[color=#%s]%s[/color]  %s\n" % [SLOT_COLORS[s].to_html(false), s, a.name]
		if D.HERO_ORDER.size() <= 18:
			txt += "\n[color=#8a8f99]Hardpoints: %s[/color]" % ", ".join(D.FRAMES[spec.frame].families)
		desc.text = txt
		cv.add_child(desc)
		var hid: String = id
		_button(cv, "DEPLOY", func(): _pick(hid), 18).custom_minimum_size = Vector2(0, 32)
	var hint := _label(v, "Right-click move/attack · Q W E R abilities (Ctrl+key to level) · 4 ward · P shop in base · B recall · Y camera lock", 15, C_DIM)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER


func _pick(id: String) -> void:
	_hero_scroll = null
	select_screen.queue_free()
	select_screen = null
	game.start_match(id)


func _page_heroes(dir: int) -> void:
	if _hero_scroll == null:
		return
	var step := 326
	_hero_scroll.scroll_vertical = clampi(_hero_scroll.scroll_vertical + dir * step, 0, _hero_scroll.get_v_scroll_bar().max_value as int)


func _style_vscroll(s: VScrollBar) -> void:
	var track := StyleBoxFlat.new()
	track.bg_color = Color(0.03, 0.02, 0.015, 0.95)
	track.border_color = Color(0.45, 0.32, 0.15)
	track.set_border_width_all(1)
	track.set_corner_radius_all(4)
	track.content_margin_left = 3
	track.content_margin_right = 3
	var grab := StyleBoxFlat.new()
	grab.bg_color = Color(0.78, 0.55, 0.24)
	grab.set_corner_radius_all(4)
	var grab_hi := grab.duplicate()
	grab_hi.bg_color = C_GOLD
	s.add_theme_stylebox_override("scroll", track)
	s.add_theme_stylebox_override("grabber", grab)
	s.add_theme_stylebox_override("grabber_highlight", grab_hi)
	s.add_theme_stylebox_override("grabber_pressed", grab_hi)
	s.custom_minimum_size.x = 18


func on_match_started() -> void:
	_set_ingame_visible(true)
	portrait_name.text = game.player.display_name
	if portrait_img:
		portrait_img.texture = hero_portrait(game.player.hero_id)
	refresh()
	if not "--rigshot" in OS.get_cmdline_user_args():
		announce("Welcome to Ironfall")


func _set_ingame_visible(v: bool) -> void:
	for n in ["Top", "Bottom", "Minimap"]:
		var c := root.get_node_or_null(n)
		if c:
			c.visible = v
	bars.visible = v


func show_game_over(victory: bool) -> void:
	if game.get("sfx"):
		game.sfx.ui("victory" if victory else "defeat", -2.0)
		var tw: Tween = game.sfx.create_tween()
		tw.tween_property(game.sfx.music, "volume_db", -30.0, 2.5)
	over_screen = ColorRect.new()
	(over_screen as ColorRect).color = Color(0, 0, 0, 0.55)
	over_screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(over_screen)
	var v := VBoxContainer.new()
	_anchor(v, Control.PRESET_CENTER, Vector2(-300, -120))
	v.custom_minimum_size = Vector2(600, 0)
	over_screen.add_child(v)
	var t := _label(v, "VICTORY" if victory else "DEFEAT", 96, C_GOLD if victory else Color(1, 0.35, 0.3))
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var p = game.player
	var s := _label(v, "%d / %d / %d   ·   %d CS   ·   level %d" % [p.kills, p.deaths, p.assists, p.cs, p.level], 22)
	s.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_button(v, "Play again", func(): get_tree().reload_current_scene(), 22)
	_button(v, "Quit", func(): get_tree().quit(), 22)


# ---------------------------------------------------------------------------------------------
# Runtime
# ---------------------------------------------------------------------------------------------

func _process(delta: float) -> void:
	var vs := get_viewport().get_visible_rect().size
	if root.size != vs:
		root.position = Vector2.ZERO
		root.size = vs
	if minimap_panel:
		# Grows smoothly toward the screen centre while hovered, anchored at the bottom-right corner.
		_mm_scale = lerpf(_mm_scale, MM_HOVER_SCALE if _mm_hover else 1.0, 1.0 - exp(-delta * 14.0))
		minimap_panel.pivot_offset = minimap_panel.size
		minimap_panel.scale = Vector2(_mm_scale, _mm_scale)
		minimap_panel.position = vs - minimap_panel.size - Vector2(10, 10)
	if _announce_t > 0:
		_announce_t -= delta
		announce_label.modulate.a = clampf(_announce_t, 0.0, 1.0)
	if _toast_t > 0:
		_toast_t -= delta
		toast_label.modulate.a = clampf(_toast_t, 0.0, 1.0)
	bars.queue_redraw()
	if game == null or game.player == null:
		return
	refresh()
	if scoreboard != null and scoreboard.visible:
		_fill_scoreboard()
	minimap.queue_redraw()
	_update_capture()
	_update_gate_timer()
	_update_aim()
	if tooltip.visible:
		tooltip.position = get_viewport().get_mouse_position() + Vector2(18, -tooltip.size.y - 10)


func refresh() -> void:
	var p = game.player
	if p == null:
		return
	top_label.text = "[%d]  ⚔  [%d]" % [game.team_kills[0], game.team_kills[1]]
	if ward_button:
		var wc: Dictionary = game.wards.charges_of(p)
		ward_button.text = "WARD (G) %d" % wc.n if wc.n > 0 else "WARD %ds" % int(ceil(wc.t))
		ward_button.modulate = Color(1, 1, 1) if wc.n > 0 else Color(0.65, 0.6, 0.55)
	var secs := int(game.time)
	clock_label.text = "%02d:%02d" % [secs / 60, secs % 60]
	level_label.text = "Level %d%s" % [p.level, ("   ·   %d point%s" % [p.skill_points, "s" if p.skill_points > 1 else ""]) if p.skill_points > 0 else ""]
	xp_bar.max_value = maxi(1, p.xp_to_next())
	xp_bar.value = p.xp
	hp_bar.max_value = p.max_hp
	hp_bar.value = p.hp
	hp_text.text = "%d / %d%s" % [int(p.hp), int(p.max_hp), ("  (+%d)" % int(p.shield)) if p.shield > 0 else ""]
	en_bar.max_value = p.max_energy
	en_bar.value = p.energy
	en_text.text = "%d / %d" % [int(p.energy), int(p.max_energy)]
	stats_label.text = "AD %d   AP %d   ARM %d\nAS %.2f   MS %.1f   CDR %d%%\nK/D/A %d/%d/%d   CS %d" % [p.ad, p.ap, p.armor, p.attack_speed, p.speed_now(), int(p.cdr * 100), p.kills, p.deaths, p.assists, p.cs]
	gold_label.text = "%d" % int(p.gold)
	for s in ability_boxes:
		var ab: Dictionary = ability_boxes[s]
		ab.plus.visible = p.can_rank_up(s)
		ab.plus.modulate.a = 0.6 + 0.4 * sin(Time.get_ticks_msec() / 150.0) if p.can_rank_up(s) else 1.0
		ab.icon.queue_redraw()
	for i in item_boxes.size():
		var b: Button = item_boxes[i]
		b.text = D.ITEMS[p.items[i]].name if i < p.items.size() else ""
		if i < p.items.size() and D.ITEMS[p.items[i]].has("active"):
			var left := float(p.active_cd.get(p.items[i], 0.0))
			b.text = "READY" if left <= 0.0 else ("%s %.0f" % [D.ITEMS[p.items[i]].name.substr(0, 6), left])
	if not p.alive:
		death_label.text = "RESPAWN IN %d" % int(ceil(p.respawn_t))
		recall_plate.visible = false
	elif p.recall_t >= 0.0:
		death_label.text = ""
		recall_plate.visible = true
		recall_plate.remain = D.RECALL_TIME - p.recall_t
		recall_plate.frac = clampf(p.recall_t / D.RECALL_TIME, 0.0, 1.0)
		recall_button.text = "B   CANCEL"
	else:
		death_label.text = ""
		recall_plate.visible = false
		recall_button.text = "B   RECALL"
	_update_buffs(p)
	if shop.visible:
		shop.update_gold()


func on_player_level() -> void:
	toast("Level %d — spend a point (Ctrl+Q/W/E/R or click +)" % game.player.level)


func _rank(slot: String) -> void:
	if game.player and game.player.rank_up(slot):
		refresh()


func announce(text: String) -> void:
	announce_label.text = text
	if game.get("sfx") and game.started:
		game.sfx.ui("announce", -7.0)
	_announce_t = 3.2


## Buff / status table: [short code, title, description, colour].
const BUFF_INFO := {
	"power_cell": ["PC", "Power Cell", "Claimed from the Power Cell camp: +15% attack speed, +6 health regen and +10% cooldown reduction.", Color(0.4, 0.9, 0.6)],
	"colossus": ["CC", "Colossus Core", "Your team slew the Colossus: +20% damage dealt.", Color(1.0, 0.7, 0.25)],
	"haste": ["OD", "Overdrive", "Bonus movement and attack speed from an ability.", Color(1.0, 0.85, 0.3)],
	"draught": ["OP", "Overpressure", "Overpressure Draught: +20 attack and +35 power.", Color(1.0, 0.5, 0.3)],
	"voltaic": ["VB", "Voltaic Barrier", "Takes reduced damage and zaps attackers.", Color(0.5, 0.8, 1.0)],
	"clamps": ["MC", "Mag-Clamps", "Bonus movement speed while clamped to the street.", Color(0.7, 0.75, 0.85)],
	"insulated": ["IN", "Insulated", "Immune to Voltaic Barrier zaps.", Color(0.8, 0.8, 0.5)],
	"flask_might": ["FM", "Flask of Might", "+32 attack and +12% attack speed. Lost if you die.", Color(1.0, 0.45, 0.3)],
	"flask_arcana": ["FA", "Flask of Arcana", "+60 power and +10% cooldown reduction. Lost if you die.", Color(0.75, 0.5, 1.0)],
	"flask_bulwark": ["FB", "Flask of Bulwark", "+35 armor and +300 max health. Lost if you die.", Color(0.65, 0.78, 1.0)],
	"flask_swift": ["FS", "Flask of Swiftness", "+1.5 move speed and +7 health regen. Lost if you die.", Color(0.5, 1.0, 0.65)],
}


## Rebuild the little buff window: a chip per active buff or status with a timer and a tooltip.
func _update_buffs(p) -> void:
	var live := {}
	for k in p.buffs.keys():
		var info: Array = BUFF_INFO.get(k, [str(k).substr(0, 2).to_upper(), str(k).capitalize(), "Active effect.", C_GOLD])
		var desc: String = info[2]
		if k == "voltaic" and p.buffs[k].has("reduce"):
			desc = "Takes %d%% less damage and zaps attackers." % int(round(float(p.buffs[k].reduce) * 100.0))
		live[k] = [info[0], info[1], desc, info[3], float(p.buffs[k].get("t", 0.0)), false]
	if p.silence_t > 0.0:
		live["silence"] = ["SI", "Silenced", "Cannot cast abilities.", Color(0.95, 0.4, 0.4), p.silence_t, true]
	if p.root_t > 0.0:
		live["root"] = ["RT", "Rooted", "Cannot move or dash. Can still attack.", Color(0.95, 0.4, 0.4), p.root_t, true]
	if p.channel_t > 0.0:
		live["aim"] = ["AM", "Aiming", "Channelling an ability.", Color(0.9, 0.8, 0.5), p.channel_t, false]
	if is_instance_valid(p.ignored) and p.ignored.alive:
		live["ignore"] = ["IG", "Ignoring " + str(p.ignored.display_name), "Auto-attacks skip this unit. Click it to target it again.", Color(0.7, 0.7, 0.75), -1.0, false]
	for k in _buff_chips.keys():
		if not live.has(k):
			_buff_chips[k].chip.queue_free()
			_buff_chips.erase(k)
	for k in live.keys():
		var v: Array = live[k]
		var tip := "%s\n%s" % [v[1], v[2]]
		if not _buff_chips.has(k):
			var chip := PanelContainer.new()
			chip.custom_minimum_size = Vector2(40, 40)
			chip.mouse_filter = Control.MOUSE_FILTER_STOP
			chip.add_theme_stylebox_override("panel", _style(Color(0.1, 0.075, 0.05, 0.95), v[3], 4, 2))
			var vb := VBoxContainer.new()
			vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
			vb.add_theme_constant_override("separation", -2)
			chip.add_child(vb)
			var g := _label(vb, v[0], 15, v[3])
			g.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			g.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var tm := _label(vb, "", 11, C_TEXT)
			tm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			tm.mouse_filter = Control.MOUSE_FILTER_IGNORE
			buff_box.add_child(chip)
			_buff_chips[k] = {"chip": chip, "timer": tm, "tip": ""}
		var c: Dictionary = _buff_chips[k]
		var t: float = v[4]
		var ts := "" if t < 0.0 else ("%d:%02d" % [int(t) / 60, int(t) % 60] if t >= 60.0 else ("%.0f" % t if t >= 10.0 else "%.1f" % t))
		c.timer.text = ts
		if c.tip != tip:
			c.tip = tip
			c.chip.tooltip_text = tip
	buff_win.visible = not _buff_chips.is_empty() and p.alive


func toast(text: String) -> void:
	toast_label.text = text
	_toast_t = 2.6


func _update_capture() -> void:
	if capture_label == null or game == null or game.gates == null or game.player == null:
		return
	var g = game.gates.nearest_contest(game.player.global_position, 16.0)
	if g == null:
		capture_panel.visible = false
		return
	var p0: float = float(g.prog[0])
	var p1: float = float(g.prog[1])
	var mine: int = game.player.team
	var frac: float = p0 if mine == 0 else p1
	var edge := Color(0.9, 0.75, 0.35)
	if p0 > p1 and p0 > 0.02:
		edge = D.TEAM_COLORS[0]
	elif p1 > p0 and p1 > 0.02:
		edge = D.TEAM_COLORS[1]
	var who := "CONTESTED" if p0 > 0.02 and p1 > 0.02 else ("Capturing… %d%%" % int(frac * 100.0) if frac > 0.02 else "Stand in the light to capture")
	capture_label.text = "%s-LANE GATE" % str(g.lane).to_upper()
	capture_status.text = who
	capture_status.add_theme_color_override("font_color", Color(1.0, 0.45, 0.35) if who == "CONTESTED" else C_TEXT)
	var sb := _style(Color(0.075, 0.055, 0.04, 0.92), edge, 8, 3)
	sb.shadow_color = Color(edge.r, edge.g, edge.b, 0.35)
	sb.shadow_size = 10
	capture_panel.add_theme_stylebox_override("panel", sb)
	_cap = {"p0": p0, "p1": p1, "edge": edge, "mine": mine}
	capture_panel.visible = true
	capture_bar.queue_redraw()


func _draw_capture_bar() -> void:
	var sz: Vector2 = capture_bar.size
	var r := Rect2(Vector2.ZERO, sz)
	capture_bar.draw_rect(r, Color(0.03, 0.025, 0.02, 1.0))
	var half := sz.x * 0.5
	var inner := Rect2(Vector2(2, 2), sz - Vector2(4, 4))
	var w0: float = inner.size.x * 0.5 * clampf(float(_cap.p0), 0.0, 1.0)
	var w1: float = inner.size.x * 0.5 * clampf(float(_cap.p1), 0.0, 1.0)
	var c0: Color = D.TEAM_COLORS[0]
	var c1: Color = D.TEAM_COLORS[1]
	capture_bar.draw_rect(Rect2(inner.position, Vector2(w0, inner.size.y)), c0)
	capture_bar.draw_rect(Rect2(inner.position + Vector2(inner.size.x - w1, 0), Vector2(w1, inner.size.y)), c1)
	# Gloss highlight and a brass centre tick, then the outer border.
	capture_bar.draw_rect(Rect2(inner.position, Vector2(w0, inner.size.y * 0.4)), Color(1, 1, 1, 0.18))
	capture_bar.draw_rect(Rect2(inner.position + Vector2(inner.size.x - w1, 0), Vector2(w1, inner.size.y * 0.4)), Color(1, 1, 1, 0.18))
	capture_bar.draw_rect(Rect2(Vector2(half - 1.5, 0), Vector2(3, sz.y)), Color(0.85, 0.65, 0.3))
	capture_bar.draw_rect(r, Color(0.85, 0.65, 0.3, 0.9), false, 2.0)


func _fmt_gate(g: Dictionary, now: float) -> String:
	var name: String = str(g.lane).to_upper()
	if g.state == "contest":
		return "%s LIVE" % name
	if g.state == "open" and int(g.owner) >= 0:
		var hold: String = "BLUE" if int(g.owner) == 0 else "RED"
		var secs := int(ceil(game.gates.until_contest(g, now)))
		return "%s %s  %d:%02d" % [name, hold, secs / 60, secs % 60]
	var secs2 := int(ceil(game.gates.until_contest(g, now)))
	return "%s %d:%02d" % [name, secs2 / 60, secs2 % 60]


func _update_gate_timer() -> void:
	if gate_timer_label == null or game == null or game.gates == null:
		return
	if not game.started or game.over:
		gate_timer_label.text = ""
		return
	var now: float = game.time
	var parts: PackedStringArray = PackedStringArray()
	for gt in game.gates.gates:
		parts.append(_fmt_gate(gt, now))
	gate_timer_label.text = "  ·  ".join(parts)


func kill_feed(killer, victim, assists: int) -> void:
	var l := _label(feed, "", 16)
	var kname: String = killer.display_name if killer != null else "Turret"
	var kc: Color = D.TEAM_COLORS[victim.team ^ 1]
	l.text = "%s  ⟶  %s%s" % [kname, victim.display_name, ("  +%d" % assists) if assists > 0 else ""]
	l.add_theme_color_override("font_color", kc.lightened(0.3))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	get_tree().create_timer(8.0).timeout.connect(l.queue_free)
	while feed.get_child_count() > 6:
		feed.get_child(0).free()


func toggle_shop() -> void:
	shop.visible = not shop.visible
	if game.get("sfx"):
		game.sfx.ui("ui_open" if shop.visible else "ui_close", -6.0)
	if shop.visible:
		_fill_shop()


func set_paused(on: bool) -> void:
	menu.visible = on
	if pause_label:
		pause_label.visible = on


func toggle_menu() -> void:
	if shop.visible:
		shop.visible = false
		return
	menu.visible = not menu.visible


func set_cursor_attack(on: bool) -> void:
	Input.set_default_cursor_shape(Input.CURSOR_CROSS if on else Input.CURSOR_ARROW)


# ---------------------------------------------------------------------------------------------
# Shop
# ---------------------------------------------------------------------------------------------

func _fill_shop() -> void:
	shop.refresh()


func _buy(id: String) -> void:
	if game.player.buy(id):
		upgrade_popup.show_item(game.player, id)
		_fill_shop()


func _item_clicked(i: int) -> void:
	var p = game.player
	if i >= p.items.size():
		return
	if D.CONSUMABLE_KEYS.has(p.items[i]):
		p.use_consumable(p.items[i])
	elif D.ITEMS[p.items[i]].has("active") and not shop.visible:
		p.use_active(p.items[i])
	elif shop.visible:
		p.sell(i)
		_fill_shop()


func _item_hover(i: int) -> void:
	var p = game.player
	if p == null or i >= p.items.size():
		return
	var it: Dictionary = D.ITEMS[p.items[i]]
	_show_tooltip("[color=#e8c35a]%s[/color]\n%s\n[color=#8a8f99]%s · sells for %d (in shop)[/color]" % [it.name, it.desc, it.family, int(it.cost * 0.6)])


func _ability_hover(slot: String) -> void:
	var p = game.player
	if p == null:
		return
	var a: Dictionary = p.ability(slot)
	var rank: int = p.ranks[slot]
	var lines := "[color=#%s]%s — %s[/color]  rank %d/%d\n%s\n" % [SLOT_COLORS[slot].to_html(false), slot, a.name, rank, p.max_rank(slot), a.desc]
	if a.has("dmg"):
		lines += "\nDamage: %s" % str(a.dmg)
	lines += "\nCooldown: %s   Cost: %d" % [str(a.cd), int(a.get("cost", 0))]
	if slot == "R":
		lines += "\n[color=#8a8f99]Unlocks at levels 6 / 11 / 16[/color]"
	_show_tooltip(lines)


func _show_tooltip(text: String) -> void:
	tooltip_label.text = text
	tooltip.visible = true
	tooltip.reset_size()


func _hide_tooltip() -> void:
	tooltip.visible = false


# ---------------------------------------------------------------------------------------------
# Aim indicators
# ---------------------------------------------------------------------------------------------

func show_aim(slot: String) -> void:
	_aim_slot = slot
	if slot == "":
		aim_range.visible = false
		aim_area.visible = false
		aim_line.visible = false
		if aim_cone:
			aim_cone.visible = false


func _update_aim() -> void:
	if _aim_slot == "" or game.player == null or not game.player.alive:
		return
	var p = game.player
	var a: Dictionary = p.ability(_aim_slot)
	var kind: String = str(a.get("kind", ""))
	var aim: String = Abilities.aim_type(p, _aim_slot)
	var rng := float(p.ability_value(_aim_slot, "range", p.ability_value(_aim_slot, "radius", 5.0)))
	var origin: Vector3 = p.global_position + Vector3(0, 0.07, 0)
	var mp: Vector3
	if game.debug_aim_at != Vector3.INF:
		mp = game.debug_aim_at
	else:
		mp = game.ground_point(get_viewport().get_mouse_position())
	var dir: Vector3 = mp - p.global_position
	dir.y = 0
	if dir.length() < 0.08:
		dir = Vector3(sin(p.facing), 0, cos(p.facing))
	var col: Color = SLOT_COLORS.get(_aim_slot, Color(0.6, 0.85, 1.0))
	var show_range := aim != "direction" and aim != "self"
	aim_range.visible = show_range
	if show_range:
		aim_range.global_position = origin
		aim_range.scale = Vector3(rng, 1, rng)
		aim_range.material_override.set_shader_parameter("color", Color(col.r, col.g, col.b, 0.38))
	aim_line.visible = false
	aim_area.visible = false
	if aim_cone:
		aim_cone.visible = false
	if aim == "direction":
		if kind == "cone":
			_place_cone(origin, dir, rng, deg_to_rad(float(p.ability_value(_aim_slot, "angle", 40.0))), col)
		else:
			var w := float(p.ability_value(_aim_slot, "width", p.ability_value(_aim_slot, "radius", 1.4)))
			if kind == "dash_strike":
				w = float(p.ability_value(_aim_slot, "radius", 2.4))
			_place_shot(origin, dir, maxf(w, 0.9), rng, col, false)
	elif aim == "point" or aim == "unit" or aim == "ally":
		var reach := minf(dir.length(), rng)
		var target: Vector3 = p.global_position + dir.normalized() * reach
		var rad := float(p.ability_value(_aim_slot, "radius", 2.0 if aim == "point" else 1.15))
		if aim == "unit" or aim == "ally":
			rad = 1.35
		aim_area.visible = true
		aim_area.global_position = target + Vector3(0, 0.08, 0)
		aim_area.scale = Vector3(rad, 1, rad)
		aim_area.material_override.set_shader_parameter("color", Color(col.r, col.g, col.b, 0.9))
		# Hairline from the caster to the landing, not a slab.
		_place_shot(origin, dir, 0.55, maxf(reach, 0.4), col, true)
	elif aim == "self":
		var rad2 := float(p.ability_value(_aim_slot, "radius", 0.0))
		if rad2 > 0.4:
			aim_area.visible = true
			aim_area.global_position = origin
			aim_area.scale = Vector3(rad2, 1, rad2)
			aim_area.material_override.set_shader_parameter("color", Color(col.r, col.g, col.b, 0.85))


func _place_shot(origin: Vector3, dir: Vector3, width: float, length: float, col: Color, thin: bool) -> void:
	var d := dir.normalized()
	aim_line.visible = true
	aim_line.global_position = origin + d * (length * 0.5)
	var tip: Vector3 = origin + d * length
	if tip.distance_to(aim_line.global_position) < 0.05:
		aim_line.visible = false
		return
	aim_line.look_at(tip, Vector3.UP)
	aim_line.scale = Vector3(width, 1, length)
	if _aim_shot_mat:
		_aim_shot_mat.set_shader_parameter("color", Color(col.r, col.g, col.b, 0.92 if not thin else 0.7))
		_aim_shot_mat.set_shader_parameter("thin", 1.0 if thin else 0.0)
		_aim_shot_mat.set_shader_parameter("chevrons", 0.0 if thin else 1.0)
		_aim_shot_mat.set_shader_parameter("tip", 0.0 if thin else 1.0)
		_aim_shot_mat.set_shader_parameter("fill", 0.07 if not thin else 0.0)


func _place_cone(origin: Vector3, dir: Vector3, length: float, half: float, col: Color) -> void:
	if aim_cone == null:
		return
	var d := dir.normalized()
	aim_cone.visible = true
	aim_cone.global_position = origin
	var tip: Vector3 = origin + d * length
	aim_cone.look_at(tip, Vector3.UP)
	aim_cone.scale = Vector3(length * 2.0, 1, length * 2.0)
	if _aim_cone_mat:
		_aim_cone_mat.set_shader_parameter("color", Color(col.r, col.g, col.b, 0.92))
		_aim_cone_mat.set_shader_parameter("half_angle", half)


# ---------------------------------------------------------------------------------------------
# Inner controls
# ---------------------------------------------------------------------------------------------

class AbilityIcon extends Control:
	var hud
	var slot := "Q"

	func _draw() -> void:
		var p = hud.game.player
		if p == null:
			return
		var r := Rect2(Vector2.ZERO, size)
		var col: Color = hud.SLOT_COLORS[slot]
		var rank: int = p.ranks[slot]
		var a: Dictionary = p.ability(slot)
		var learned := rank > 0
		draw_rect(r, Color(0.04, 0.045, 0.06, 1.0))
		# Emblem
		var base := col.darkened(0.55) if learned else Color(0.12, 0.12, 0.13)
		draw_rect(r.grow(-3), base)
		var center := size * 0.5 + Vector2(0, -6)
		draw_circle(center, 20, col.darkened(0.25) if learned else Color(0.2, 0.2, 0.22))
		draw_arc(center, 20, 0, TAU, 32, col.lightened(0.3) if learned else Color(0.3, 0.3, 0.3), 2.0)
		var f: Font = hud.font
		draw_string(f, center + Vector2(-8, 9), slot, HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Color(1, 1, 1, 0.95 if learned else 0.4))
		var name_txt: String = a.name
		draw_string(f, Vector2(4, size.y - 6), name_txt, HORIZONTAL_ALIGNMENT_CENTER, size.x - 8, 11, Color(1, 1, 1, 0.85 if learned else 0.4))
		# Second press pending (Phase Anchor): pulsing gold frame + countdown.
		if p.recast.has(slot):
			var rt: float = p.recast[slot].t
			var win: float = float(a.get("window", 3.0))
			var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.012)
			draw_rect(Rect2(0, size.y * (1.0 - rt / win), size.x, size.y * rt / win), Color(1.0, 0.8, 0.3, 0.18 + 0.12 * pulse))
			draw_rect(r.grow(-1), Color(1.0, 0.85, 0.35, 0.6 + 0.4 * pulse), false, 3.0)
			draw_string(f, Vector2(0, size.y * 0.5 + 2), "RETURN", HORIZONTAL_ALIGNMENT_CENTER, size.x, 15, Color(1, 0.92, 0.6))
			draw_string(f, Vector2(0, size.y * 0.5 + 20), "%.1f" % rt, HORIZONTAL_ALIGNMENT_CENTER, size.x, 15, Color(1, 1, 1))
		# Silenced: no abilities.
		elif learned and p.silence_t > 0.0:
			draw_rect(r, Color(0.35, 0.1, 0.5, 0.6))
			draw_line(Vector2(8, 8), size - Vector2(8, 8), Color(0.9, 0.6, 1.0, 0.9), 3.0)
			draw_string(f, Vector2(0, size.y * 0.5 + 6), "JAMMED", HORIZONTAL_ALIGNMENT_CENTER, size.x, 14, Color(1, 0.85, 1.0))
		# Cooldown sweep
		elif learned and p.cds[slot] > 0.0:
			var frac: float = clampf(p.cds[slot] / maxf(p.cooldown_of(slot), 0.01), 0.0, 1.0)
			draw_rect(Rect2(0, 0, size.x, size.y * frac), Color(0, 0, 0, 0.62))
			draw_string(f, size * 0.5 + Vector2(-14, 8), "%.0f" % ceil(p.cds[slot]) if p.cds[slot] >= 1.0 else "%.1f" % p.cds[slot], HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color(1, 1, 1))
		elif learned and p.energy < float(a.get("cost", 0)):
			draw_rect(r, Color(0.05, 0.1, 0.4, 0.5))
		# Rank pips
		var mr: int = p.max_rank(slot)
		for i in mr:
			var x := 6 + i * ((size.x - 12) / mr)
			draw_rect(Rect2(x, 3, (size.x - 12) / mr - 3, 4), col if i < rank else Color(0.25, 0.25, 0.28))
		draw_rect(r, col if learned else Color(0.3, 0.3, 0.32), false, 2.0)
		if slot == "R" and not learned:
			draw_string(f, Vector2(4, 30), "LV 6", HORIZONTAL_ALIGNMENT_CENTER, size.x - 8, 12, Color(1, 0.6, 0.5, 0.8))


class BarsLayer extends Control:
	func _ground_ring(c: Camera3D, centre: Vector3, r: float, col: Color, w: float) -> void:
		var pts := PackedVector2Array()
		for i in 49:
			var a := TAU * i / 48.0
			var q := centre + Vector3(cos(a) * r, 0.1, sin(a) * r)
			if c.is_position_behind(q):
				return
			pts.append(c.unproject_position(q))
		draw_polyline(pts, col, w, true)

	const D = preload("res://scripts/data.gd")
	const Unit = preload("res://scripts/unit.gd")
	var hud

	## A square bracketed around a unit on screen (target marker / ignored marker).
	func _square(c: Camera3D, u, col: Color, pad: float) -> void:
		var corners := PackedVector2Array()
		var r: float = u.radius + pad
		var h: float = u.height + 0.6
		for p in [Vector3(-r, 0.2, -r), Vector3(r, 0.2, -r), Vector3(r, 0.2, r), Vector3(-r, 0.2, r), Vector3(-r, h, -r), Vector3(r, h, -r), Vector3(r, h, r), Vector3(-r, h, r)]:
			var q: Vector3 = u.global_position + p
			if c.is_position_behind(q):
				return
			corners.append(c.unproject_position(q))
		var box := Rect2(corners[0], Vector2.ZERO)
		for pt in corners:
			box = box.expand(pt)
		box = box.grow(3.0)
		var pulse := 0.75 + 0.25 * sin(Time.get_ticks_msec() * 0.008)
		draw_rect(box, Color(col.r, col.g, col.b, 0.95 * pulse), false, 3.0)
		# Corner ticks so it reads as a targeting reticle.
		var L := 11.0
		for s in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
			var corner := Vector2(box.end.x if s.x > 0 else box.position.x, box.end.y if s.y > 0 else box.position.y)
			draw_line(corner, corner - Vector2(s.x * L, 0), col, 4.0)
			draw_line(corner, corner - Vector2(0, s.y * L), col, 4.0)

	func _draw() -> void:
		var g = hud.game
		if g == null or g.cam == null or not g.started:
			return
		var c: Camera3D = g.cam.camera
		var f: Font = hud.font
		var p = g.player
		if p != null:
			# (The attack target is marked in 3D by scripts/target_fx.gd: gear ring + halo.)
			if is_instance_valid(p.ignored) and p.ignored.alive and p.ignored.visible and p.ignored != p.target:
				_square(c, p.ignored, Color(0.6, 0.6, 0.65), 0.3)
		for u in g.units:
			if not is_instance_valid(u) or not u.alive or not u.visible:
				continue
			if u.kind == Unit.Kind.STRUCTURE and u.invulnerable and u.hp >= u.max_hp:
				pass
			var top: Vector3 = u.global_position + Vector3(0, u.height + 0.9, 0)
			if c.is_position_behind(top):
				continue
			var sp := c.unproject_position(top)
			if sp.x < -100 or sp.y < -50 or sp.x > size.x + 100 or sp.y > size.y + 50:
				continue
			var w := 46.0
			var h := 5.0
			var col: Color
			if u.team == 2:
				col = Color(0.95, 0.7, 0.25)
			elif g.player != null and u.team == g.player.team:
				col = Color(0.3, 0.8, 1.0) if u != g.player else Color(0.35, 0.95, 0.4)
			else:
				col = Color(1.0, 0.3, 0.25)
			if u.kind == Unit.Kind.HERO:
				w = 104.0
				h = 10.0
			elif u.kind == Unit.Kind.STRUCTURE:
				w = 120.0
				h = 9.0
			elif u.kind == Unit.Kind.CAMP:
				w = 60.0 * minf(2.0, D.CAMPS[u.ctype].size)
			var x := sp.x - w * 0.5
			var y := sp.y
			draw_rect(Rect2(x - 1, y - 1, w + 2, h + 2), Color(0, 0, 0, 0.85))
			var frac: float = clampf(u.hp / u.max_hp, 0.0, 1.0)
			draw_rect(Rect2(x, y, w * frac, h), col)
			if u.shield > 0.0:
				var sf: float = clampf(u.shield / u.max_hp, 0.0, 1.0 - frac)
				draw_rect(Rect2(x + w * frac, y, w * sf, h), Color(0.9, 0.9, 0.9))
			if u.kind == Unit.Kind.HERO:
				# Tick marks every 100 hp like League.
				var ticks := int(u.max_hp / 100.0)
				for i in range(1, ticks + 1):
					var tx = x + w * (i * 100.0 / u.max_hp)
					draw_line(Vector2(tx, y), Vector2(tx, y + (h if i % 10 == 0 else h * 0.5)), Color(0, 0, 0, 0.55), 1.0)
				draw_rect(Rect2(x - 22, y - 3, 20, h + 6), Color(0.05, 0.05, 0.07, 0.95))
				draw_string(f, Vector2(x - 22, y + h), str(u.level), HORIZONTAL_ALIGNMENT_CENTER, 20, 13, Color(1, 0.9, 0.6))
				draw_string(f, Vector2(x, y - 4), u.display_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, col.lightened(0.35))
				var en: float = clampf(u.energy / maxf(1.0, u.max_energy), 0.0, 1.0)
				draw_rect(Rect2(x, y + h + 1, w * en, 3), Color(0.3, 0.6, 1.0))
				if u.is_stunned():
					draw_string(f, Vector2(x + w + 4, y + h), "STUN", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(1, 0.9, 0.3))
			if u.kind == Unit.Kind.STRUCTURE and u.invulnerable:
				draw_string(f, Vector2(x, y - 3), "SHIELDED", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.8, 0.8, 0.9, 0.8))
		# Ward placement preview: range ring round the player + lantern vision circle at the cursor.
		if g.ward_aim and g.player != null:
			var W = g.wards
			var pp: Vector3 = g.player.global_position
			var mp3: Vector3 = g.ground_point(get_viewport().get_mouse_position())
			var dd := Vector3(mp3.x - pp.x, 0, mp3.z - pp.z)
			if dd.length() > W.PLACE_RANGE:
				dd = dd.normalized() * W.PLACE_RANGE
			_ground_ring(c, pp, W.PLACE_RANGE, Color(1.0, 0.8, 0.4, 0.7), 2.0)
			_ground_ring(c, pp + dd, W.SIGHT, Color(1.0, 0.85, 0.5, 0.45), 2.0)
			_ground_ring(c, pp + dd, 0.8, Color(1.0, 0.85, 0.5, 0.95), 3.0)
		# (Hover and target highlights are drawn in 3D by scripts/target_fx.gd.)


class MinimapLayer extends Control:
	const D = preload("res://scripts/data.gd")
	const Unit = preload("res://scripts/unit.gd")
	var hud

	func _world_to_mm(p: Vector3) -> Vector2:
		return Vector2((p.x + 120.0) / 240.0 * size.x, (p.z + 120.0) / 240.0 * size.y)

	func _mm_to_world(m: Vector2) -> Vector3:
		return Vector3(m.x / size.x * 240.0 - 120.0, 0, m.y / size.y * 240.0 - 120.0)

	func _draw() -> void:
		var g = hud.game
		if g == null or g.player == null:
			return
		var pt: int = g.player.team
		var now := Time.get_ticks_msec() / 1000.0
		# Ward vision + lantern markers (own team's, and enemy ones currently revealed).
		for w in g.wards.wards:
			var wm := _world_to_mm(Vector3(w.pos.x, 0, w.pos.y))
			if w.team == pt:
				var rr: float = g.wards.SIGHT / 240.0 * size.x
				draw_circle(wm, rr, Color(1.0, 0.85, 0.5, 0.10))
				draw_arc(wm, rr, 0, TAU, 32, Color(1.0, 0.85, 0.5, 0.45), 1.0, true)
			elif not (is_instance_valid(w.node) and w.node.visible):
				continue
			var wc: Color = D.TEAM_COLORS[w.team]
			var dia := PackedVector2Array([wm + Vector2(0, -5), wm + Vector2(4, 0), wm + Vector2(0, 5), wm + Vector2(-4, 0)])
			draw_colored_polygon(dia, Color(0, 0, 0))
			draw_colored_polygon(PackedVector2Array([wm + Vector2(0, -3.5), wm + Vector2(2.8, 0), wm + Vector2(0, 3.5), wm + Vector2(-2.8, 0)]), wc.lerp(Color(1, 0.85, 0.5), 0.4))
		# Repair (green) and fuel (blue) cubes: filled when ready, hollow while respawning.
		if g.get("pickups") != null:
			for c in g.pickups.cubes:
				var cm := _world_to_mm(c.pos)
				var pc: Color = g.pickups.COLORS[c.kind]
				var r := Rect2(cm - Vector2(3.5, 3.5), Vector2(7, 7))
				if c.up:
					draw_rect(r.grow(1.0), Color(0, 0, 0, 0.8))
					draw_rect(r, pc)
				else:
					draw_rect(r, Color(pc.r, pc.g, pc.b, 0.45), false, 1.0)
		# Lane gates: diamond. Dark when locked, gold while contestable, team colour when held.
		if g.get("gates") != null:
			for gt in g.gates.gates:
				var gm := _world_to_mm(gt.pos)
				var gc := Color(0.35, 0.32, 0.28)
				if gt.state == "contest":
					gc = Color(1.0, 0.85, 0.35)
				elif gt.state == "open" and int(gt.owner) >= 0:
					gc = D.TEAM_COLORS[int(gt.owner)]
				var dia := PackedVector2Array([gm + Vector2(0, -6), gm + Vector2(6, 0), gm + Vector2(0, 6), gm + Vector2(-6, 0)])
				draw_colored_polygon(dia, Color(0, 0, 0))
				draw_colored_polygon(PackedVector2Array([gm + Vector2(0, -4.2), gm + Vector2(4.2, 0), gm + Vector2(0, 4.2), gm + Vector2(-4.2, 0)]), gc)
		var heroes_to_draw: Array = []
		for u in g.units:
			if not is_instance_valid(u) or not u.alive:
				continue
			if u.team != pt and not u.visible_to[pt]:
				continue
			var mp := _world_to_mm(u.global_position)
			var col: Color = D.TEAM_COLORS[u.team] if u.team < 2 else Color(0.95, 0.75, 0.3)
			match u.kind:
				Unit.Kind.HERO:
					heroes_to_draw.append(u)   # drawn last so they sit on top of minions/structures
				Unit.Kind.MINION:
					draw_rect(Rect2(mp - Vector2(1.5, 1.5), Vector2(3, 3)), col)
				Unit.Kind.STRUCTURE:
					draw_rect(Rect2(mp - Vector2(4, 4), Vector2(8, 8)), Color(0, 0, 0))
					draw_rect(Rect2(mp - Vector2(3, 3), Vector2(6, 6)), col)
				Unit.Kind.CAMP:
					draw_circle(mp, 3.0, col)
		# Heroes: enemies first, then allies, then the player on top of everything.
		heroes_to_draw.sort_custom(func(x, y): return _hero_rank(x, g, pt) < _hero_rank(y, g, pt))
		for u in heroes_to_draw:
			var mp := _world_to_mm(u.global_position)
			var col: Color = D.TEAM_COLORS[u.team]
			var initial: String = String(u.display_name).substr(0, 1).to_upper()
			if u == g.player:
				# You: big gold-ringed marker with a facing arrow and a pulsing halo.
				var pulse := fmod(now, 1.4) / 1.4
				draw_arc(mp, 9.0 + pulse * 12.0, 0, TAU, 32, Color(1.0, 0.85, 0.35, 0.8 * (1.0 - pulse)), 2.0, true)
				var fwd := Vector2(sin(u.facing), cos(u.facing))
				var side := Vector2(-fwd.y, fwd.x)
				var tip := mp + fwd * 15.0
				draw_colored_polygon(PackedVector2Array([tip + fwd * 1.5, mp + fwd * 8.0 + side * 6.0, mp + fwd * 8.0 - side * 6.0]), Color(0, 0, 0))
				draw_colored_polygon(PackedVector2Array([tip, mp + fwd * 9.0 + side * 4.5, mp + fwd * 9.0 - side * 4.5]), Color(1.0, 0.85, 0.35))
				draw_circle(mp, 10.0, Color(0, 0, 0))
				draw_circle(mp, 8.5, Color(1.0, 0.85, 0.35))
				draw_circle(mp, 6.5, col)
				draw_string(hud.font, mp + Vector2(-5, 5), initial, HORIZONTAL_ALIGNMENT_CENTER, 10, 12, Color(1, 1, 1))
			elif u.team == pt:
				# Allies: team-coloured disc with a white rim and their initial.
				draw_circle(mp, 8.0, Color(0, 0, 0))
				draw_circle(mp, 7.0, Color(0.95, 0.95, 0.95))
				draw_circle(mp, 5.5, col)
				draw_string(hud.font, mp + Vector2(-5, 4.5), initial, HORIZONTAL_ALIGNMENT_CENTER, 10, 10, Color(1, 1, 1))
			else:
				# Enemies: dark-rimmed red marker.
				draw_circle(mp, 7.5, Color(0, 0, 0))
				draw_circle(mp, 6.0, col)
				draw_string(hud.font, mp + Vector2(-5, 4.5), initial, HORIZONTAL_ALIGNMENT_CENTER, 10, 10, Color(1, 1, 1))
		# Camera footprint
		var c: Camera3D = g.cam.camera
		var vs := get_viewport_rect().size
		var corners := [Vector2(0, 0), Vector2(vs.x, 0), Vector2(vs.x, vs.y), Vector2(0, vs.y)]
		var pts := PackedVector2Array()
		for s in corners:
			pts.append(_world_to_mm(g.ground_point(s)))
		pts.append(pts[0])
		draw_polyline(pts, Color(1, 1, 1, 0.8), 1.5)

	func _hero_rank(u, g, pt: int) -> int:
		return 2 if u == g.player else (1 if u.team == pt else 0)

	func _gui_input(event: InputEvent) -> void:
		var g = hud.game
		if g == null or g.player == null:
			return
		if event is InputEventMouseButton and event.pressed:
			var w := _mm_to_world(event.position)
			if event.button_index == MOUSE_BUTTON_LEFT:
				g.cam.locked = false
				g.cam.look_at_point(w)
			elif event.button_index == MOUSE_BUTTON_RIGHT:
				g.player.order_move(w)
			accept_event()
		elif event is InputEventMouseMotion and (event.button_mask & MOUSE_BUTTON_MASK_LEFT):
			g.cam.locked = false
			g.cam.look_at_point(_mm_to_world(event.position))
			accept_event()


## The recall channel plate. Drawn, not a stock label, so it reads cleaner than the rest of the HUD.
class RecallPlate extends Control:
	var frac := 0.0
	var remain := 6.0

	func _ready() -> void:
		custom_minimum_size = Vector2(300, 96)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _process(_delta: float) -> void:
		if visible:
			queue_redraw()

	func _draw() -> void:
		var font := ThemeDB.fallback_font
		var r := Rect2(Vector2.ZERO, size)
		draw_rect(r, Color(0.05, 0.035, 0.025, 0.9))
		draw_rect(r, Color(0.86, 0.66, 0.32, 0.95), false, 2.0)
		draw_rect(r.grow(-5.0), Color(0.55, 0.4, 0.18, 0.55), false, 1.0)
		var title := "RECALLING"
		var tw := 0.0
		for i in title.length():
			tw += font.get_char_size(title.unicode_at(i), 15).x + 3.0
		var x := (size.x - tw) * 0.5
		for i in title.length():
			var ch := title.substr(i, 1)
			draw_string(font, Vector2(x, 24), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(1.0, 0.84, 0.42))
			x += font.get_char_size(title.unicode_at(i), 15).x + 3.0
		var num := "%.1f" % remain
		draw_string(font, Vector2(0, 62), num, HORIZONTAL_ALIGNMENT_CENTER, size.x, 36, Color(0.98, 0.94, 0.86))
		var track := Rect2(22, 74, size.x - 44, 7)
		draw_rect(track, Color(0.12, 0.09, 0.06, 1.0))
		var fill := Rect2(track.position, Vector2(track.size.x * frac, track.size.y))
		draw_rect(fill, Color(1.0, 0.72, 0.28, 1.0))
		if fill.size.x > 1.0:
			draw_rect(Rect2(fill.position.x + fill.size.x - 2.0, track.position.y - 2.0, 2.0, track.size.y + 4.0), Color(1, 0.95, 0.8))
		draw_string(font, Vector2(0, 94), "HOLD STILL", HORIZONTAL_ALIGNMENT_CENTER, size.x, 11, Color(0.7, 0.62, 0.5))
