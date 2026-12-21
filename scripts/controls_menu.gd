extends Control
## Controls & settings overlay: brass-framed field manual listing every binding with drawn keycaps
## and mouse icons, plus live settings (edge pan, pan speed, camera lock, health bars, volume,
## brightness, graphics quality) persisted to user://ironfall_settings.cfg. Opened from the pause
## menu or with F1; Esc/F1 closes.

const CFG_PATH := "user://ironfall_settings.cfg"
const C_WOOD := Color(0.075, 0.05, 0.032, 0.985)
const C_WOOD2 := Color(0.1, 0.067, 0.042, 1.0)
const C_BRASS := Color(0.86, 0.66, 0.34)
const C_BRASS_DK := Color(0.45, 0.32, 0.15)
const C_GOLD := Color(1.0, 0.82, 0.35)
const C_TEXT := Color(0.93, 0.88, 0.8)
const C_DIM := Color(0.66, 0.6, 0.52)
const PANEL_SIZE := Vector2(1600, 990)

const DEFAULTS := {
	"edge_pan": true,
	"pan_speed": 1.0,
	"cam_lock": true,
	"overhead_bars": true,
	"bar_numbers": true,
	"volume": 80.0,
	"music": 70.0,
	"effects": 85.0,
	"brightness": 70.0,
	"quality": "auto",
}

const SECTIONS := [
	["Movement & Camera", [
		["RMB", "Move, or attack the target under the cursor"],
		["Shift+RMB", "Ignore that enemy: no auto-attack until you click it or the ground"],
		["A + LMB", "Attack-move: engage the nearest enemy"],
		["S", "Stop all orders"],
		["Y", "Toggle camera lock"],
		["Space", "Hold to centre the camera on your hero"],
		["← ↑ ↓ →", "Pan the camera (unlocked)"],
		["Wheel", "Zoom in / out"],
		["LMB / RMB", "On minimap: pan camera / move hero"],
	]],
	["Interface", [
		["Tab", "Hold to show the scoreboard"],
		["Esc", "Cancel aiming, or open the menu"],
		["F1", "Open this controls screen"],
	]],
	["Combat & Abilities", [
		["Q W E R", "Hold to aim, release or LMB to cast"],
		["Ctrl + Q", "Rank up an ability (Ctrl + W / E / R)"],
		["RMB / Esc", "Cancel an aimed ability"],
		["B", "Recall to base"],
	]],
	["Items, Shop & Wards", [
		["P", "Open / close the platform shop"],
		["1", "Use a repair kit"],
		["2", "Drink a boiler tonic (energy + HP)"],
		["3", "Drink an overpressure draught (+ATK/POWER)"],
		["4 / G", "Aim a watch-lantern ward; press again or LMB to place"],
		["Lane gates", "Top unlocks at 2:00, bot at 3:00, then each every 7 min. Minions already take the short cut; hold a gate and your minions through it get a 10% shield. Stand on a gate to capture it. HUD shows a countdown"],
		["Pickups", "Walk onto a green repair cube (heals 30% HP) or a blue fuel cube (refills 40% energy); they respawn after 60s"],
		["F", "Smash an enemy ward within reach"],
		["LMB", "Item slot: use a consumable or an active (snare / stun) · in shop: sell"],
		["Hover", "Buff chips (top-left) show what each buff does · Flasks (shop after 12:00) last 4 min, lost on death"],
	]],
]

var game: Node
var hud
var settings := DEFAULTS.duplicate()
var from_menu := false
var hint: Control
var _widgets := {}
var _font: Font
var _serif: Font
var _knob_tex: Texture2D


func setup(g: Node) -> void:
	game = g
	hud = g.hud
	_font = hud.font
	_serif = hud.serif
	name = "ControlsMenu"
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_load()
	_build()
	_build_hint()
	apply()


# ---------------------------------------------------------------------------------------------
# Open / close
# ---------------------------------------------------------------------------------------------

func open(from_pause_menu := false) -> void:
	from_menu = from_pause_menu
	if hud.menu:
		hud.menu.visible = false
	_sync_widgets()
	visible = true
	move_to_front()


func close() -> void:
	visible = false
	if from_menu and hud.menu:
		hud.menu.visible = true
	from_menu = false


func toggle() -> void:
	if visible:
		close()
	else:
		open()


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey:
		if event.pressed and not event.echo and event.physical_keycode in [KEY_ESCAPE, KEY_F1]:
			close()
		# Swallow keys so the match does not react while the manual is open (Tab release still
		# passes so the scoreboard can never get stuck open).
		if event.pressed or event.physical_keycode != KEY_TAB:
			get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	if hint:
		hint.visible = game.started and not game.over and not visible


# ---------------------------------------------------------------------------------------------
# Settings
# ---------------------------------------------------------------------------------------------

func _load() -> void:
	var cf := ConfigFile.new()
	if cf.load(CFG_PATH) != OK:
		return
	for k in DEFAULTS:
		settings[k] = cf.get_value("settings", k, DEFAULTS[k])


func _save() -> void:
	var cf := ConfigFile.new()
	for k in settings:
		cf.set_value("settings", k, settings[k])
	cf.save(CFG_PATH)


func set_setting(key: String, value) -> void:
	settings[key] = value
	if key == "cam_lock" and game.cam:
		game.cam.locked = bool(value)
	apply()
	_save()


## Push current settings into the live game (also called at match start).
func apply() -> void:
	var cam = game.cam
	if cam:
		cam.edge_pan = bool(settings.edge_pan)
		cam.pan_speed = cam.PAN_SPEED * float(settings.pan_speed)
	if hud.bars and game.started:
		hud.bars.visible = bool(settings.overhead_bars)
	for l in [hud.hp_text, hud.en_text]:
		if l:
			l.visible = bool(settings.bar_numbers)
	var v := float(settings.volume) / 100.0
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(v, 0.0001)))
	AudioServer.set_bus_mute(0, v <= 0.001)
	# Music (and the city ambience with it) and effects have their own buses (scripts/sfx.gd).
	for pair in [["Music", "music", -6.0], ["Ambience", "music", -10.0], ["Effects", "effects", 0.0]]:
		var bi := AudioServer.get_bus_index(pair[0])
		if bi >= 0:
			var lv := float(settings.get(pair[1], 100.0)) / 100.0
			AudioServer.set_bus_volume_db(bi, pair[2] + linear_to_db(maxf(lv, 0.0001)))
			AudioServer.set_bus_mute(bi, lv <= 0.001)
	var Env = load("res://scripts/world_env.gd")
	Env.apply_quality(game, str(settings.get("quality", "auto")))
	Env.apply_brightness(game, float(settings.get("brightness", 70.0)))


func _reset_defaults() -> void:
	settings = DEFAULTS.duplicate()
	if game.cam:
		game.cam.locked = bool(settings.cam_lock)
	apply()
	_save()
	_sync_widgets()


func _sync_widgets() -> void:
	for k in _widgets:
		var w = _widgets[k]
		if w is Toggle:
			w.on = bool(settings[k])
			w.queue_redraw()
		elif w is HSlider:
			w.set_value_no_signal(float(settings[k]))
			_slider_text(k)
		elif w is Button and w.has_meta("options"):
			_sync_choice(k, w.get_meta("options"))
	if game.cam and _widgets.has("cam_lock"):
		_widgets.cam_lock.on = game.cam.locked if game.started else bool(settings.cam_lock)
		_widgets.cam_lock.queue_redraw()


# ---------------------------------------------------------------------------------------------
# Build
# ---------------------------------------------------------------------------------------------

func _label(parent: Node, text: String, size: int, col: Color, f: Font = null) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", f if f else _font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	l.add_theme_constant_override("outline_size", 3)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


func _sbox(bg: Color, edge: Color, radius: int, border: int) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = edge
	s.set_border_width_all(border)
	s.set_corner_radius_all(radius)
	s.content_margin_left = 14
	s.content_margin_right = 14
	s.content_margin_top = 6
	s.content_margin_bottom = 6
	s.anti_aliasing = true
	return s


func _button(parent: Control, text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_override("font", _font)
	b.add_theme_font_size_override("font_size", 18)
	b.add_theme_stylebox_override("normal", _sbox(Color(0.17, 0.115, 0.07), C_BRASS_DK, 6, 2))
	b.add_theme_stylebox_override("hover", _sbox(Color(0.24, 0.17, 0.09), C_GOLD, 6, 2))
	b.add_theme_stylebox_override("pressed", _sbox(Color(0.3, 0.22, 0.1), C_GOLD, 6, 2))
	b.add_theme_color_override("font_color", C_TEXT)
	b.add_theme_color_override("font_hover_color", C_GOLD)
	b.add_theme_color_override("font_pressed_color", C_GOLD)
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(cb)
	parent.add_child(b)
	return b


func _build() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.0, 0.62)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)

	var frame := Frame.new()
	frame.custom_minimum_size = PANEL_SIZE
	frame.set_anchors_preset(Control.PRESET_CENTER)
	frame.offset_left = -PANEL_SIZE.x * 0.5
	frame.offset_top = -PANEL_SIZE.y * 0.5
	frame.offset_right = PANEL_SIZE.x * 0.5
	frame.offset_bottom = PANEL_SIZE.y * 0.5
	frame.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(frame)

	var m := MarginContainer.new()
	m.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right"]:
		m.add_theme_constant_override("margin_" + side, 44)
	m.add_theme_constant_override("margin_top", 22)
	m.add_theme_constant_override("margin_bottom", 26)
	frame.add_child(m)
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 10)
	m.add_child(outer)

	# Header
	var head := VBoxContainer.new()
	head.add_theme_constant_override("separation", 0)
	outer.add_child(head)
	var t := _label(head, "CONTROLS", 44, C_GOLD, _serif)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.add_theme_constant_override("outline_size", 6)
	var st := _label(head, "Field manual of the Ironfall engineer", 17, C_DIM)
	st.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var rule := Rule.new()
	rule.custom_minimum_size = Vector2(0, 18)
	rule.ornate = true
	outer.add_child(rule)

	# Close button in the corner
	var x := Button.new()
	x.text = "✕"
	x.focus_mode = Control.FOCUS_NONE
	x.add_theme_font_size_override("font_size", 22)
	x.add_theme_stylebox_override("normal", _sbox(Color(0.17, 0.115, 0.07), C_BRASS_DK, 20, 2))
	x.add_theme_stylebox_override("hover", _sbox(Color(0.35, 0.14, 0.08), C_GOLD, 20, 2))
	x.add_theme_stylebox_override("pressed", _sbox(Color(0.45, 0.16, 0.08), C_GOLD, 20, 2))
	x.add_theme_color_override("font_color", C_TEXT)
	x.add_theme_color_override("font_hover_color", C_GOLD)
	for sname in ["normal", "hover", "pressed"]:
		var sb: StyleBoxFlat = x.get_theme_stylebox(sname)
		sb.content_margin_left = 0
		sb.content_margin_right = 0
		sb.content_margin_top = 0
		sb.content_margin_bottom = 0
	x.custom_minimum_size = Vector2(42, 42)
	x.position = Vector2(PANEL_SIZE.x - 42 - 26, 24)
	x.size = Vector2(42, 42)
	x.tooltip_text = "Close (Esc)"
	x.pressed.connect(close)
	frame.add_child(x)

	# Body: three columns
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 22)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	outer.add_child(body)
	var c1 := _column(body)
	_section(c1, SECTIONS[0])
	body.add_child(_vrule())
	var c2 := _column(body)
	_section(c2, SECTIONS[2])
	_section(c2, SECTIONS[3])
	body.add_child(_vrule())
	var c3 := _column(body)
	_section(c3, SECTIONS[1])
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 14)
	c3.add_child(gap)
	_settings(c3)

	# Footer
	var rule2 := Rule.new()
	rule2.custom_minimum_size = Vector2(0, 10)
	outer.add_child(rule2)
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 10)
	outer.add_child(foot)
	_keys(foot, "Esc")
	_label(foot, "or", 16, C_DIM).size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_keys(foot, "F1")
	_label(foot, "to close   ·   settings are saved automatically", 16, C_DIM).size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(sp)
	_button(foot, "Reset settings", _reset_defaults)
	var cb := _button(foot, "   Close   ", close)
	cb.add_theme_color_override("font_color", C_GOLD)


func _column(parent: Control) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.size_flags_stretch_ratio = 1.0
	v.add_theme_constant_override("separation", 6)
	parent.add_child(v)
	return v


func _vrule() -> Control:
	var r := VRule.new()
	r.custom_minimum_size = Vector2(6, 0)
	return r


func _section_title(parent: Control, title: String) -> void:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	parent.add_child(h)
	var gear := Gear.new()
	gear.custom_minimum_size = Vector2(22, 30)
	h.add_child(gear)
	var l := _label(h, title.to_upper(), 22, C_GOLD, _serif)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var line := Rule.new()
	line.custom_minimum_size = Vector2(0, 30)
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(line)


func _section(parent: Control, sec: Array) -> void:
	if parent.get_child_count() > 0:
		var gap := Control.new()
		gap.custom_minimum_size = Vector2(0, 14)
		parent.add_child(gap)
	_section_title(parent, sec[0])
	var i := 0
	for row in sec[1]:
		var bg := PanelContainer.new()
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(1, 0.85, 0.6, 0.035) if i % 2 == 0 else Color(0, 0, 0, 0)
		sb.set_corner_radius_all(5)
		sb.content_margin_left = 8
		sb.content_margin_right = 8
		sb.content_margin_top = 3
		sb.content_margin_bottom = 3
		bg.add_theme_stylebox_override("panel", sb)
		parent.add_child(bg)
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 14)
		h.custom_minimum_size = Vector2(0, 38)
		bg.add_child(h)
		var kc := HBoxContainer.new()
		kc.custom_minimum_size = Vector2(150, 0)
		kc.add_theme_constant_override("separation", 5)
		kc.alignment = BoxContainer.ALIGNMENT_END
		h.add_child(kc)
		_keys(kc, row[0])
		var d := _label(h, row[1], 17, C_TEXT)
		d.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		d.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		i += 1


## Render a key spec like "Ctrl + Q", "4 / G", "A + LMB" as keycaps / mouse icons.
func _keys(parent: Control, spec: String) -> void:
	for tok in spec.split(" ", false):
		if tok == "+" or tok == "/":
			var l := _label(parent, tok, 18, C_DIM)
			l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		elif tok in ["LMB", "RMB", "Wheel"]:
			var mi := MouseIcon.new()
			mi.which = tok
			mi.custom_minimum_size = Vector2(26, 34)
			mi.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			parent.add_child(mi)
		else:
			var k := Keycap.new()
			k.text = tok
			k.font = _font
			var w := _font.get_string_size(tok, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
			k.custom_minimum_size = Vector2(maxf(34.0, w + 20.0), 34)
			k.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			parent.add_child(k)


func _settings(parent: Control) -> void:
	_section_title(parent, "Settings")
	_setting_toggle(parent, "edge_pan", "Edge panning", "Scroll when the cursor touches a screen edge")
	_setting_slider(parent, "pan_speed", "Camera pan speed", "Edge and arrow-key panning speed", 0.4, 2.5, 0.05)
	_setting_toggle(parent, "cam_lock", "Camera lock", "Follow your hero · Y toggles in a match")
	_setting_toggle(parent, "overhead_bars", "Overhead health bars", "Health bars and names above every unit")
	_setting_toggle(parent, "bar_numbers", "Health & energy numbers", "Show values on your hero's HP and energy bars")
	_setting_slider(parent, "volume", "Master volume", "Everything", 0.0, 100.0, 1.0)
	_setting_slider(parent, "music", "Music & ambience", "Soundtrack (Duel on the Rim, looping) and city sounds", 0.0, 100.0, 1.0)
	_setting_slider(parent, "effects", "Effects volume", "Weapons, engines, interface", 0.0, 100.0, 1.0)
	_setting_slider(parent, "brightness", "Brightness", "Map lighting. 70 is the authored dusk; lower if the cobbles feel washed", 40.0, 100.0, 1.0)
	_setting_choice(parent, "quality", "Graphics quality", "Auto matches the tier to your GPU. Low / Medium suit older laptops and integrated graphics: lighter shadows, fewer effects, 3D rendered at 75% resolution", ["auto", "low", "medium", "high", "ultra"])


func _setting_row(parent: Control, title: String, desc: String) -> HBoxContainer:
	var bg := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.0, 0.0, 0.0, 0.22)
	sb.border_color = Color(C_BRASS_DK, 0.55)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	bg.add_theme_stylebox_override("panel", sb)
	parent.add_child(bg)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	bg.add_child(h)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(v)
	_label(v, title, 18, C_TEXT)
	var d := _label(v, desc, 14, C_DIM)
	d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return h


func _setting_toggle(parent: Control, key: String, title: String, desc: String) -> void:
	var h := _setting_row(parent, title, desc)
	var t := Toggle.new()
	t.custom_minimum_size = Vector2(62, 30)
	t.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	t.on = bool(settings[key])
	t.font = _font
	t.changed.connect(func(on: bool): set_setting(key, on))
	h.add_child(t)
	_widgets[key] = t


func _setting_slider(parent: Control, key: String, title: String, desc: String, lo: float, hi: float, step: float) -> void:
	var h := _setting_row(parent, title, desc)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	v.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(v)
	var val := _label(v, "", 16, C_GOLD)
	val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.value = float(settings[key])
	s.custom_minimum_size = Vector2(170, 22)
	s.focus_mode = Control.FOCUS_NONE
	_style_slider(s)
	v.add_child(s)
	_widgets[key] = s
	_widgets[key + "_label"] = val
	s.value_changed.connect(func(x: float):
		set_setting(key, x)
		_slider_text(key))
	_slider_text(key)


func _slider_text(key: String) -> void:
	var l: Label = _widgets.get(key + "_label")
	if l == null:
		return
	var x := float(settings[key])
	l.text = ("%d%%" % roundi(x * 100.0)) if key == "pan_speed" else ("Muted" if x <= 0.0 else "%d%%" % roundi(x))


## Brass cycle button: each click steps to the next option in `options`.
func _setting_choice(parent: Control, key: String, title: String, desc: String, options: Array) -> void:
	var h := _setting_row(parent, title, desc)
	var b := _button(h, "", func(): _cycle_choice(key, options))
	b.custom_minimum_size = Vector2(150, 36)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.set_meta("options", options)
	_widgets[key] = b
	_sync_choice(key, options)


func _cycle_choice(key: String, options: Array) -> void:
	var i := options.find(str(settings[key]))
	set_setting(key, options[(i + 1) % options.size()])
	_sync_choice(key, options)


func _sync_choice(key: String, options: Array) -> void:
	var b = _widgets.get(key)
	if b == null:
		return
	var val := str(settings[key])
	if val == "auto":
		# Show what Auto actually resolved to on this machine.
		var Env = load("res://scripts/world_env.gd")
		val += " · " + Env.detect_tier().to_upper()
	b.text = val


func _style_slider(s: HSlider) -> void:
	var track := StyleBoxFlat.new()
	track.bg_color = Color(0.03, 0.02, 0.015)
	track.border_color = C_BRASS_DK
	track.set_border_width_all(1)
	track.set_corner_radius_all(4)
	track.content_margin_top = 4
	track.content_margin_bottom = 4
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(0.78, 0.55, 0.24)
	fill.set_corner_radius_all(4)
	fill.content_margin_top = 4
	fill.content_margin_bottom = 4
	var fill_hi := fill.duplicate()
	fill_hi.bg_color = C_GOLD
	s.add_theme_stylebox_override("slider", track)
	s.add_theme_stylebox_override("grabber_area", fill)
	s.add_theme_stylebox_override("grabber_area_highlight", fill_hi)
	if _knob_tex == null:
		_knob_tex = _make_knob(20)
	s.add_theme_icon_override("grabber", _knob_tex)
	s.add_theme_icon_override("grabber_highlight", _knob_tex)


func _make_knob(d: int) -> Texture2D:
	var img := Image.create(d, d, false, Image.FORMAT_RGBA8)
	var c := Vector2(d, d) * 0.5
	for y in d:
		for x in d:
			var r := Vector2(x + 0.5, y + 0.5).distance_to(c)
			var a := clampf(d * 0.5 - r, 0.0, 1.0)
			if a <= 0.0:
				continue
			var col: Color
			if r > d * 0.5 - 2.5:
				col = Color(0.22, 0.14, 0.06)
			else:
				var hl := clampf(1.0 - Vector2(x + 0.5, y + 0.5).distance_to(c - Vector2(3, 3)) / (d * 0.5), 0.0, 1.0)
				col = Color(0.72, 0.52, 0.24).lerp(Color(1.0, 0.9, 0.6), hl)
			col.a = a
			img.set_pixel(x, y, col)
	return ImageTexture.create_from_image(img)


func _build_hint() -> void:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 6)
	h.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	h.offset_left = -136
	h.offset_right = -12
	h.offset_top = 10
	h.offset_bottom = 38
	h.alignment = BoxContainer.ALIGNMENT_END
	h.modulate = Color(1, 1, 1, 0.72)
	h.mouse_filter = Control.MOUSE_FILTER_STOP
	h.tooltip_text = "Controls & settings"
	h.gui_input.connect(func(e: InputEvent):
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			open())
	h.mouse_entered.connect(func(): h.modulate = Color(1, 1, 1, 1))
	h.mouse_exited.connect(func(): h.modulate = Color(1, 1, 1, 0.72))
	var k := Keycap.new()
	k.text = "F1"
	k.font = _font
	k.small = true
	k.custom_minimum_size = Vector2(30, 24)
	k.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	k.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(k)
	var l := _label(h, "Controls", 15, C_TEXT)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hint = h
	hint.visible = false
	hud.root.add_child(h)


# ---------------------------------------------------------------------------------------------
# Drawn widgets
# ---------------------------------------------------------------------------------------------

## Dark-wood panel with grain, double brass border and corner rivets.
class Frame extends Control:
	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		# Drop shadow
		for i in 6:
			var g := float(i + 1) * 4.0
			draw_rect(r.grow(g), Color(0, 0, 0, 0.07), true)
		var bg := StyleBoxFlat.new()
		bg.bg_color = Color(0.075, 0.05, 0.032, 0.985)
		bg.set_corner_radius_all(14)
		bg.border_color = Color(0.86, 0.66, 0.34)
		bg.set_border_width_all(3)
		bg.anti_aliasing = true
		draw_style_box(bg, r)
		# Wood grain: faint wavy horizontal streaks
		var rng := RandomNumberGenerator.new()
		rng.seed = 7
		for i in 70:
			var y := rng.randf_range(16, size.y - 16)
			var x0 := rng.randf_range(16, size.x * 0.6)
			var ln := rng.randf_range(160, 620)
			var pts := PackedVector2Array()
			var ph := rng.randf() * TAU
			for s in 13:
				var x := x0 + ln * s / 12.0
				if x > size.x - 16:
					break
				pts.append(Vector2(x, y + sin(ph + s * 0.6) * 2.5))
			if pts.size() > 1:
				draw_polyline(pts, Color(0.2, 0.13, 0.07, rng.randf_range(0.18, 0.4)), rng.randf_range(1.0, 2.0), true)
		# Inner brass line
		var inner := StyleBoxFlat.new()
		inner.draw_center = false
		inner.set_corner_radius_all(9)
		inner.border_color = Color(0.86, 0.66, 0.34, 0.4)
		inner.set_border_width_all(1)
		inner.anti_aliasing = true
		draw_style_box(inner, r.grow(-9))
		# Rivets
		for p in [Vector2(20, 20), Vector2(size.x - 20, 20), Vector2(20, size.y - 20), Vector2(size.x - 20, size.y - 20)]:
			_rivet(p)
		for fx in [0.25, 0.5, 0.75]:
			_rivet(Vector2(size.x * fx, 9.5), 3.5)
			_rivet(Vector2(size.x * fx, size.y - 9.5), 3.5)

	func _rivet(p: Vector2, rad := 6.0) -> void:
		draw_circle(p + Vector2(1, 1.5), rad, Color(0, 0, 0, 0.6))
		draw_circle(p, rad, Color(0.55, 0.38, 0.17))
		draw_circle(p - Vector2(rad, rad) * 0.25, rad * 0.6, Color(0.95, 0.78, 0.45))
		draw_arc(p, rad, 0, TAU, 20, Color(0.3, 0.2, 0.08), 1.0, true)


## Brass divider; ornate = centred diamond flourish.
class Rule extends Control:
	var ornate := false

	func _draw() -> void:
		var y := size.y * 0.5
		var c := Color(0.86, 0.66, 0.34, 0.75)
		if ornate:
			var mid := size.x * 0.5
			draw_line(Vector2(0, y), Vector2(mid - 22, y), c, 1.5, true)
			draw_line(Vector2(mid + 22, y), Vector2(size.x, y), c, 1.5, true)
			draw_line(Vector2(40, y + 4), Vector2(mid - 30, y + 4), Color(c, 0.3), 1.0, true)
			draw_line(Vector2(mid + 30, y + 4), Vector2(size.x - 40, y + 4), Color(c, 0.3), 1.0, true)
			var d := PackedVector2Array([Vector2(mid, y - 8), Vector2(mid + 14, y), Vector2(mid, y + 8), Vector2(mid - 14, y)])
			draw_colored_polygon(d, Color(0.86, 0.66, 0.34))
			draw_circle(Vector2(mid, y), 3.0, Color(0.2, 0.12, 0.05))
		else:
			draw_line(Vector2(0, y), Vector2(size.x, y), Color(c, 0.45), 1.0, true)


class VRule extends Control:
	func _draw() -> void:
		var x := size.x * 0.5
		draw_line(Vector2(x, 8), Vector2(x, size.y - 8), Color(0.86, 0.66, 0.34, 0.28), 1.0, true)
		draw_circle(Vector2(x, 8), 2.5, Color(0.86, 0.66, 0.34, 0.6))
		draw_circle(Vector2(x, size.y - 8), 2.5, Color(0.86, 0.66, 0.34, 0.6))


## Small brass cog used as a section bullet.
class Gear extends Control:
	func _draw() -> void:
		var c := size * 0.5
		var col := Color(0.86, 0.66, 0.34)
		var pts := PackedVector2Array()
		var teeth := 8
		for i in teeth * 4:
			var a := TAU * i / float(teeth * 4)
			var rr := 10.0 if (i % 4) < 2 else 7.5
			pts.append(c + Vector2(cos(a), sin(a)) * rr)
		draw_colored_polygon(pts, col)
		draw_circle(c, 3.5, Color(0.08, 0.05, 0.03))


## Keyboard keycap: rounded, bevelled brass-on-walnut key with a deeper bottom edge.
class Keycap extends Control:
	var text := ""
	var font: Font
	var small := false

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		var base := StyleBoxFlat.new()
		base.bg_color = Color(0.11, 0.075, 0.04)
		base.set_corner_radius_all(6)
		base.border_color = Color(0.5, 0.36, 0.17)
		base.set_border_width_all(1)
		base.anti_aliasing = true
		draw_style_box(base, r)
		var top := StyleBoxFlat.new()
		top.bg_color = Color(0.25, 0.18, 0.1)
		top.set_corner_radius_all(5)
		top.border_color = Color(0.92, 0.72, 0.4, 0.85)
		top.set_border_width_all(1)
		top.anti_aliasing = true
		var face := Rect2(2, 1.5, size.x - 4, size.y - (5.0 if not small else 4.0))
		draw_style_box(top, face)
		# Top sheen
		draw_line(face.position + Vector2(5, 2), Vector2(face.end.x - 5, face.position.y + 2), Color(1, 0.9, 0.7, 0.22), 1.0)
		var fs := 13 if small else (16 if text.length() <= 6 else 14)
		var asc := font.get_ascent(fs)
		var dsc := font.get_descent(fs)
		var y := face.position.y + (face.size.y + asc - dsc) * 0.5
		draw_string(font, Vector2(face.position.x, y), text, HORIZONTAL_ALIGNMENT_CENTER, face.size.x, fs, Color(1.0, 0.93, 0.78))


## Mouse glyph with the relevant button (or wheel) lit in gold.
class MouseIcon extends Control:
	var which := "LMB"

	func _draw() -> void:
		var r := Rect2(Vector2(1, 0), size - Vector2(2, 0))
		var gold := Color(1.0, 0.8, 0.35)
		var edge := Color(0.92, 0.72, 0.4)
		var body := StyleBoxFlat.new()
		body.bg_color = Color(0.2, 0.14, 0.08)
		body.set_corner_radius_all(int(r.size.x * 0.5))
		body.border_color = edge
		body.set_border_width_all(2)
		body.anti_aliasing = true
		draw_style_box(body, r)
		var split := r.position.y + r.size.y * 0.44
		var midx := r.position.x + r.size.x * 0.5
		if which == "LMB" or which == "RMB":
			var hl := StyleBoxFlat.new()
			hl.bg_color = gold
			hl.anti_aliasing = true
			var rad := int(r.size.x * 0.5) - 2
			var hr: Rect2
			if which == "LMB":
				hl.corner_radius_top_left = rad
				hr = Rect2(r.position.x + 2, r.position.y + 2, r.size.x * 0.5 - 2, split - r.position.y - 2)
			else:
				hl.corner_radius_top_right = rad
				hr = Rect2(midx, r.position.y + 2, r.size.x * 0.5 - 2, split - r.position.y - 2)
			draw_style_box(hl, hr)
		draw_line(Vector2(r.position.x + 2, split), Vector2(r.end.x - 2, split), edge, 1.5, true)
		draw_line(Vector2(midx, r.position.y + 2), Vector2(midx, split), edge, 1.5, true)
		if which == "Wheel":
			var wr := Rect2(midx - 3, r.position.y + 5, 6, split - r.position.y - 9)
			var w := StyleBoxFlat.new()
			w.bg_color = gold
			w.set_corner_radius_all(3)
			w.anti_aliasing = true
			draw_style_box(w, wr)


## Brass pill toggle switch.
class Toggle extends Control:
	signal changed(on: bool)
	var on := true
	var font: Font

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	func _gui_input(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			on = not on
			queue_redraw()
			changed.emit(on)
			accept_event()

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.55, 0.38, 0.14) if on else Color(0.07, 0.05, 0.035)
		sb.border_color = Color(1.0, 0.82, 0.45) if on else Color(0.45, 0.32, 0.15)
		sb.set_border_width_all(2)
		sb.set_corner_radius_all(int(size.y * 0.5))
		sb.anti_aliasing = true
		draw_style_box(sb, r)
		var kr := size.y * 0.5 - 4.0
		var kx := size.x - size.y * 0.5 if on else size.y * 0.5
		var kc := Vector2(kx, size.y * 0.5)
		draw_circle(kc + Vector2(0, 1.5), kr, Color(0, 0, 0, 0.5))
		draw_circle(kc, kr, Color(1.0, 0.88, 0.6) if on else Color(0.5, 0.44, 0.36))
		draw_circle(kc - Vector2(2, 2), kr * 0.45, Color(1, 1, 1, 0.35))
		if font:
			var txt := "ON" if on else "OFF"
			var tx := 7.0 if on else size.y - 2.0
			draw_string(font, Vector2(tx, size.y * 0.5 + 5), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(1, 0.95, 0.85, 0.9) if on else Color(0.6, 0.55, 0.48))
