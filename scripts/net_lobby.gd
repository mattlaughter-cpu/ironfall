extends ColorRect
## The screen where friends gather before a match: the host sees the address to share and a Start
## button; a friend types the host's address and picks a hero.

const D = preload("res://scripts/data.gd")

var game: Node
var net: Node
var hud: Node
var hosting := true
var address := ""
var _box: VBoxContainer
var _status: Label
var _players: VBoxContainer
var _addr_edit: LineEdit
var _name_edit: LineEdit
var _hero_pick: OptionButton
var _start: Button
var _connected := false


func setup(g: Node, host: bool, addr: String) -> void:
	game = g
	net = g.net
	hud = g.hud
	hosting = host
	address = addr


func _ready() -> void:
	color = Color(0.02, 0.02, 0.03, 0.82)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	net.lobby_changed.connect(_refresh)
	net.join_failed.connect(_failed)
	net.joined.connect(func(): _connected = true; _build())
	net.host_lost.connect(func(): _failed("The host closed the game."))
	if net.my_name == "Player":
		net.my_name = OS.get_environment("USERNAME") if OS.get_environment("USERNAME") != "" else (OS.get_environment("USER") if OS.get_environment("USER") != "" else "Player")
	if hosting:
		if net.host_game():
			_connected = true
		_build()
	else:
		_build()


func _clear() -> void:
	if _box:
		_box.queue_free()


func _build() -> void:
	_clear()
	var panel: PanelContainer = hud._panel(self)
	hud._anchor(panel, Control.PRESET_CENTER, Vector2(-380, -330))
	panel.custom_minimum_size = Vector2(760, 0)
	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", 12)
	panel.add_child(_box)
	var t: Label = hud._label(_box, "HOST A GAME" if hosting else "JOIN A GAME", 40, hud.C_GOLD)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	var nrow := HBoxContainer.new()
	_box.add_child(nrow)
	hud._label(nrow, "Your name", 18, hud.C_DIM).custom_minimum_size = Vector2(130, 0)
	_name_edit = LineEdit.new()
	_name_edit.text = net.my_name
	_name_edit.max_length = 16
	_name_edit.custom_minimum_size = Vector2(240, 0)
	_name_edit.text_changed.connect(func(s): net.my_name = s.strip_edges() if s.strip_edges() != "" else "Player")
	nrow.add_child(_name_edit)

	if not hosting and not _connected:
		var arow := HBoxContainer.new()
		_box.add_child(arow)
		hud._label(arow, "Host address", 18, hud.C_DIM).custom_minimum_size = Vector2(130, 0)
		_addr_edit = LineEdit.new()
		_addr_edit.text = address
		_addr_edit.placeholder_text = "e.g. 203.0.113.7 or 192.168.1.20"
		_addr_edit.custom_minimum_size = Vector2(380, 0)
		_addr_edit.text_submitted.connect(func(_s): _connect())
		arow.add_child(_addr_edit)
		hud._button(arow, "CONNECT", _connect, 18)
		_status = hud._label(_box, "Ask your friend for the address shown on their Host screen.", 16, hud.C_DIM)
		_status.autowrap_mode = TextServer.AUTOWRAP_WORD
		_status.custom_minimum_size = Vector2(700, 0)
		hud._button(_box, "BACK", _back, 18)
		return

	# Hero choice
	var hrow := HBoxContainer.new()
	_box.add_child(hrow)
	hud._label(hrow, "Your hero", 18, hud.C_DIM).custom_minimum_size = Vector2(130, 0)
	_hero_pick = OptionButton.new()
	_hero_pick.custom_minimum_size = Vector2(300, 0)
	var sel := 0
	for i in D.HERO_ORDER.size():
		var id: String = D.HERO_ORDER[i]
		var tex: Texture2D = hud.hero_portrait(id)
		if tex:
			_hero_pick.add_icon_item(tex, "%s  (%s)" % [D.HEROES[id].name, D.HEROES[id].title], i)
		else:
			_hero_pick.add_item("%s  (%s)" % [D.HEROES[id].name, D.HEROES[id].title], i)
		if id == net.my_hero:
			sel = i
	_hero_pick.select(sel)
	_hero_pick.item_selected.connect(func(i): net.set_hero(D.HERO_ORDER[i]))
	hrow.add_child(_hero_pick)

	if hosting:
		var mrow := HBoxContainer.new()
		_box.add_child(mrow)
		hud._label(mrow, "Friends play", 18, hud.C_DIM).custom_minimum_size = Vector2(130, 0)
		var mode := OptionButton.new()
		mode.add_item("Co-op: on my team against the bots", 0)
		mode.add_item("Versus: split between the two teams", 1)
		mode.select(1 if net.versus else 0)
		mode.item_selected.connect(func(i): net.set_versus(i == 1))
		mrow.add_child(mode)
		var addr := RichTextLabel.new()
		addr.name = "Addr"
		addr.bbcode_enabled = true
		addr.fit_content = true
		addr.custom_minimum_size = Vector2(700, 0)
		addr.add_theme_font_override("normal_font", hud.font)
		addr.add_theme_font_size_override("normal_font_size", 17)
		_box.add_child(addr)

	hud._label(_box, "PLAYERS", 18, hud.C_DIM)
	_players = VBoxContainer.new()
	_box.add_child(_players)
	_status = hud._label(_box, net.info, 15, hud.C_DIM)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD
	_status.custom_minimum_size = Vector2(700, 0)
	var brow := HBoxContainer.new()
	brow.add_theme_constant_override("separation", 14)
	_box.add_child(brow)
	if hosting:
		_start = hud._button(brow, "START MATCH", func(): net.host_start(), 22)
		_start.custom_minimum_size = Vector2(240, 48)
	hud._button(brow, "LEAVE", _back, 18).custom_minimum_size = Vector2(120, 48)
	_refresh()


func _connect() -> void:
	var a := _addr_edit.text.strip_edges()
	if a == "":
		_status.text = "Type the host's address first."
		return
	_status.text = "Connecting to %s …" % a
	net.my_hero = net.my_hero
	net.join_game(a)


func _failed(msg: String) -> void:
	_connected = false
	_build()
	if _status:
		_status.text = msg
		_status.add_theme_color_override("font_color", Color(1.0, 0.5, 0.4))


func _back() -> void:
	net.leave()
	game.lobby_ui = null
	queue_free()


func _refresh() -> void:
	if _players == null or not is_instance_valid(_players):
		return
	for c in _players.get_children():
		c.queue_free()
	for id in net.lobby:
		var e: Dictionary = net.lobby[id]
		var row := HBoxContainer.new()
		_players.add_child(row)
		var me: bool = id == net.my_id()
		hud._label(row, ("▸ " if me else "   ") + e.name + ("  (host)" if id == 1 else ""), 18, hud.C_GOLD if me else hud.C_TEXT).custom_minimum_size = Vector2(300, 0)
		hud._label(row, D.HEROES[e.hero].name if D.HEROES.has(e.hero) else e.hero, 18, hud.C_DIM)
	if _status:
		_status.text = net.info
	var addr = _box.get_node_or_null("Addr") if _box else null
	if addr and hosting:
		var t := "[color=#c9a24a]Friends type this address[/color]  (port %d, UDP)\n" % net.PORT
		if net.public_ip != "":
			t += "  Over the internet:  [b]%s[/b]\n" % net.public_ip
		else:
			t += "  Over the internet:  looking it up…\n"
		for ip in net.local_ips:
			t += "  Same network or VPN:  [b]%s[/b]\n" % ip
		addr.text = t
	if _start:
		_start.text = "START MATCH  (%d player%s)" % [net.lobby.size(), "" if net.lobby.size() == 1 else "s"]
