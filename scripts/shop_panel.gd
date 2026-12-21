extends PanelContainer
## Platform refit shop. Left: category tabs (Recommended / All / Supplies / each hardpoint family).
## Centre: a search box + filters, and either an upgrade tree (family tabs: tier I -> II -> III with
## both branches and connector lines) or a card grid. Right: details of the selected item with full
## stats, its upgrade path, and a big BUY button. Bottom: your six hardpoints (click to sell).
## Double-click or right-click an item card to buy it straight away.

const D = preload("res://scripts/data.gd")

const GOLD := Color(0.95, 0.76, 0.38)
const DIM := Color(0.62, 0.57, 0.5)
const TEXT := Color(0.92, 0.88, 0.8)
const EDGE := Color(0.72, 0.52, 0.26, 0.85)
const GOOD := Color(0.55, 0.9, 0.5)
const BAD := Color(1.0, 0.45, 0.35)
const FAMILY_COLORS := {
	"consumable": Color(0.55, 0.85, 0.6), "plating": Color(0.75, 0.78, 0.85), "melee": Color(1.0, 0.5, 0.35),
	"ballistic": Color(1.0, 0.75, 0.3), "energy": Color(0.45, 0.75, 1.0), "servo": Color(0.85, 0.65, 0.4),
	"mobility": Color(0.6, 0.95, 0.85), "core": Color(0.85, 0.55, 1.0), "mend": Color(0.55, 0.95, 0.7), "aux": Color(1.0, 0.45, 0.55),
}
const STAT_NAMES := {"hp": "Hull (HP)", "ad": "Attack", "ap": "Power", "armor": "Armour", "as": "Attack speed",
	"speed": "Move speed", "cdr": "Cooldowns", "regen": "Repair /s", "energy": "Energy", "lifesteal": "Lifesteal", "heal": "Healing", "hit_slow": "Slow on hit", "phys_vamp": "Physical vamp", "spell_vamp": "Spell vamp", "thorns": "Reflect"}

const SHORT_STATS := {"hp": "hull", "ad": "attack", "ap": "power", "armor": "armour", "as": "atk speed",
	"speed": "move", "cdr": "cooldowns", "regen": "repair/s", "energy": "energy", "lifesteal": "lifesteal", "heal": "healing", "hit_slow": "slow on hit", "phys_vamp": "phys vamp", "spell_vamp": "spell vamp", "thorns": "reflect"}

var hud
var game
var category := "recommended"
var selected := ""
var search := ""
var only_affordable := false
var _tabs := {}
var _center: Control
var _scroll: ScrollContainer
var _gold_label: Label
var _sub_label: Label
var _detail: VBoxContainer
var _slots: HBoxContainer
var _search_edit: LineEdit
var _last_click := {"id": "", "t": 0}


static func fmt_stat(k: String, v) -> String:
	match k:
		"as", "cdr", "lifesteal", "heal", "hit_slow", "phys_vamp", "spell_vamp", "thorns":
			return "+%d%%" % int(round(float(v) * 100.0))
		"speed":
			return "+%.1f" % float(v)
		_:
			return "+%d" % int(v)


func setup(h) -> void:
	hud = h
	game = h.game
	custom_minimum_size = Vector2(1300, 720)
	add_theme_stylebox_override("panel", _box(Color(0.075, 0.055, 0.04, 0.97), EDGE, 10, 2))
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 10)
	add_child(outer)
	# Header ------------------------------------------------------------------
	var hdr := HBoxContainer.new()
	outer.add_child(hdr)
	var tv := VBoxContainer.new()
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(tv)
	_lbl(tv, "PLATFORM REFIT", 32, GOLD, true)
	_sub_label = _lbl(tv, "", 15, DIM)
	_sub_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var scrap_icon := TextureRect.new()
	scrap_icon.texture = load("res://assets/ui/scrap.svg")
	scrap_icon.custom_minimum_size = Vector2(40, 40)
	scrap_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	scrap_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	scrap_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hdr.add_child(scrap_icon)
	_gold_label = _lbl(hdr, "", 30, GOLD, true)
	_gold_label.custom_minimum_size = Vector2(200, 0)
	_gold_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	var close := _btn(hdr, "✕  Close (P)", func(): hud.toggle_shop(), 16)
	close.custom_minimum_size = Vector2(140, 44)
	outer.add_child(_rule())
	# Body --------------------------------------------------------------------
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 12)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	outer.add_child(body)
	# Tabs
	var tabs := VBoxContainer.new()
	tabs.custom_minimum_size = Vector2(170, 0)
	tabs.add_theme_constant_override("separation", 4)
	body.add_child(tabs)
	for cat in ["recommended", "all", "consumable", "plating", "melee", "ballistic", "energy", "servo", "mobility", "core", "mend", "aux"]:
		var label: String = {"recommended": "★  Recommended", "all": "▦  All hardware"}.get(cat, "")
		if label == "":
			label = "   " + D.FAMILY_NAMES[cat]
		var b := _btn(tabs, label, func(): _set_category(cat), 16)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size = Vector2(170, 38)
		_tabs[cat] = b
	# Centre
	var mid := VBoxContainer.new()
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.add_theme_constant_override("separation", 8)
	body.add_child(mid)
	var filt := HBoxContainer.new()
	filt.add_theme_constant_override("separation", 10)
	mid.add_child(filt)
	_search_edit = LineEdit.new()
	_search_edit.placeholder_text = "Search hardware or stats (e.g. armour, speed)…"
	_search_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_search_edit.custom_minimum_size = Vector2(0, 36)
	_search_edit.add_theme_font_override("font", hud.font)
	_search_edit.add_theme_font_size_override("font_size", 15)
	_search_edit.add_theme_stylebox_override("normal", _box(Color(0.04, 0.03, 0.025, 1), Color(0.45, 0.34, 0.2, 0.8), 6, 1))
	_search_edit.add_theme_stylebox_override("focus", _box(Color(0.05, 0.04, 0.03, 1), GOLD, 6, 1))
	_search_edit.text_changed.connect(func(t): search = t.strip_edges().to_lower(); refresh())
	filt.add_child(_search_edit)
	var aff := CheckBox.new()
	aff.text = "Affordable only"
	aff.add_theme_font_override("font", hud.font)
	aff.add_theme_font_size_override("font_size", 15)
	aff.add_theme_color_override("font_color", TEXT)
	aff.toggled.connect(func(on): only_affordable = on; refresh())
	filt.add_child(aff)
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	mid.add_child(_scroll)
	# Details
	var right := PanelContainer.new()
	right.custom_minimum_size = Vector2(320, 0)
	right.add_theme_stylebox_override("panel", _box(Color(0.05, 0.038, 0.028, 0.95), Color(0.45, 0.34, 0.2, 0.7), 8, 1))
	body.add_child(right)
	_detail = VBoxContainer.new()
	_detail.add_theme_constant_override("separation", 6)
	right.add_child(_detail)
	outer.add_child(_rule())
	# Hardpoints ----------------------------------------------------------------
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 10)
	outer.add_child(foot)
	_lbl(foot, "HARDPOINTS", 16, DIM, true).custom_minimum_size = Vector2(130, 0)
	_slots = HBoxContainer.new()
	_slots.add_theme_constant_override("separation", 8)
	foot.add_child(_slots)
	var hint := _lbl(foot, "Click a fitted part to sell it (60%).\nDouble- or right-click a card to buy.", 13, DIM)
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT


# --------------------------------------------------------------------------------------------
# Refresh
# --------------------------------------------------------------------------------------------

func refresh() -> void:
	var p = game.player
	if p == null:
		return
	var fams: Array = D.FRAMES[p.spec.frame].families
	for cat in _tabs:
		var b: Button = _tabs[cat]
		var fits: bool = cat in ["recommended", "all", "consumable"] or cat in fams
		b.add_theme_color_override("font_color", GOLD if cat == category else (TEXT if fits else Color(0.45, 0.42, 0.38)))
		b.add_theme_stylebox_override("normal", _box(Color(0.2, 0.13, 0.07, 0.95) if cat == category else Color(0.1, 0.075, 0.05, 0.8), GOLD if cat == category else Color(0.35, 0.27, 0.17, 0.5), 6, 1))
		b.tooltip_text = "" if fits else "Your %s has no %s hardpoint" % [D.FRAMES[p.spec.frame].name.to_lower(), cat]
	update_gold()
	for c in _scroll.get_children():
		c.queue_free()
	if category in D.FAMILY_NAMES and category != "consumable":
		_scroll.add_child(_build_tree(category))
	else:
		_scroll.add_child(_build_grid(_list_for(category)))
	if selected == "" or not D.ITEMS.has(selected):
		var l := _list_for(category)
		selected = l[0] if l.size() > 0 else "repair"
	_fill_detail()
	_fill_slots()


func update_gold() -> void:
	var p = game.player
	if p == null:
		return
	_gold_label.text = "%d scrap" % int(p.gold)
	var where: String = "At your dropship — refit available" if game.in_fountain(p) or not p.alive else "Browse only — return to your dropship (B) to refit"
	_sub_label.text = "%s  ·  %s  ·  hardpoints: %s  ·  %s" % [p.display_name, D.FRAMES[p.spec.frame].name, ", ".join(D.FRAMES[p.spec.frame].families), where]


func _list_for(cat: String) -> Array:
	var p = game.player
	var out: Array = []
	var src: Array = D.RECOMMENDED.get(p.hero_id, []) + ["repair", "tonic", "lantern"] if cat == "recommended" else D.ITEM_ORDER
	for id in src:
		var it: Dictionary = D.ITEMS[id]
		if cat not in ["recommended", "all"] and it.family != cat:
			continue
		if cat == "all" and not p.fits_platform(id):
			continue
		if not _passes_filters(id):
			continue
		if id not in out:
			out.append(id)
	return out


func _passes_filters(id: String) -> bool:
	var it: Dictionary = D.ITEMS[id]
	if only_affordable and game.player.price_for(id) > game.player.gold:
		return false
	if search == "":
		return true
	var hay: String = (it.name + " " + it.desc + " " + it.family + " " + D.FAMILY_NAMES[it.family]).to_lower()
	for k in it.stats:
		hay += " " + STAT_NAMES.get(k, k).to_lower() + " " + k
	return hay.contains(search)


# --------------------------------------------------------------------------------------------
# Centre views
# --------------------------------------------------------------------------------------------

func _build_grid(ids: Array) -> Control:
	var g := GridContainer.new()
	g.columns = 3
	g.add_theme_constant_override("h_separation", 10)
	g.add_theme_constant_override("v_separation", 10)
	if ids.is_empty():
		var l := _lbl(g, "Nothing matches.", 16, DIM)
		l.custom_minimum_size = Vector2(300, 60)
	for id in ids:
		g.add_child(_card(id))
	return g


## Upgrade tree for one family: tier columns with connector lines from each part to its upgrades.
func _build_tree(fam: String) -> Control:
	var tree := TreeView.new()
	tree.shop = self
	var tiers := {1: [], 2: [], 3: []}
	for id in D.ITEM_ORDER:
		var it: Dictionary = D.ITEMS[id]
		if it.family == fam and _passes_filters(id):
			tiers[int(it.tier)].append(id)
	# Order tier 3 to line up behind its tier-2 parent.
	var t3: Array = []
	for parent in tiers[2]:
		for id in tiers[3]:
			if D.ITEMS[id].get("from", "") == parent:
				t3.append(id)
	for id in tiers[3]:
		if id not in t3:
			t3.append(id)
	tiers[3] = t3
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 34)
	tree.add_child(cols)
	for t in [1, 2, 3]:
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 14)
		cols.add_child(col)
		_lbl(col, ["", "TIER I", "TIER II", "TIER III"][t], 15, DIM, true).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		if t == 1 and tiers[2].size() > 1:
			# Centre the single root between its two branches.
			var sp := Control.new()
			sp.custom_minimum_size = Vector2(0, 65)
			col.add_child(sp)
		for id in tiers[t]:
			var c := _card(id, 216.0)
			col.add_child(c)
			tree.cards[id] = c
	if not game.player.fits_platform(tiers[1][0] if tiers[1].size() > 0 else "repair"):
		var warn := _lbl(tree, "", 15, BAD)
		warn.text = "Your %s can't mount %s hardware." % [D.FRAMES[game.player.spec.frame].name.to_lower(), D.FAMILY_NAMES[fam].to_lower()]
		warn.position = Vector2(0, 470)
	tree.custom_minimum_size = Vector2(0, 500)
	return tree


func _card(id: String, w: float = 246.0) -> Control:
	var p = game.player
	var it: Dictionary = D.ITEMS[id]
	var fits: bool = p.fits_platform(id)
	var owned: bool = id in p.items
	var why: String = p.can_buy(id)
	var price: int = p.price_for(id)
	var card := Button.new()
	card.custom_minimum_size = Vector2(w, 92)
	card.focus_mode = Control.FOCUS_NONE
	card.toggle_mode = false
	var edge: Color = GOLD if id == selected else (GOOD.darkened(0.2) if owned else (EDGE if fits else Color(0.3, 0.28, 0.25, 0.5)))
	var bg := Color(0.16, 0.11, 0.065, 0.98) if id == selected else (Color(0.11, 0.08, 0.05, 0.95) if fits else Color(0.06, 0.05, 0.04, 0.85))
	card.add_theme_stylebox_override("normal", _box(bg, edge, 8, 2 if id == selected or owned else 1))
	card.add_theme_stylebox_override("hover", _box(bg.lightened(0.06), GOLD, 8, 2))
	card.add_theme_stylebox_override("pressed", _box(bg.lightened(0.1), GOLD, 8, 2))
	card.gui_input.connect(func(e): _card_input(e, id))
	card.mouse_entered.connect(func(): pass)
	var h := HBoxContainer.new()
	h.set_anchors_preset(Control.PRESET_FULL_RECT)
	h.offset_left = 8
	h.offset_right = -8
	h.offset_top = 6
	h.offset_bottom = -6
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_theme_constant_override("separation", 8)
	card.add_child(h)
	var icon := ItemIcon.new()
	icon.family = it.family
	icon.tier = int(it.tier)
	icon.item_id = id
	icon.dim = not fits
	icon.custom_minimum_size = Vector2(54, 54)
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(icon)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 0)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(v)
	var n := _lbl(v, it.name, 15, GOLD if fits else DIM, true)
	n.clip_text = true
	var stats := []
	for k in it.stats:
		stats.append("%s %s" % [fmt_stat(k, it.stats[k]), SHORT_STATS.get(k, k)])
	var sl := _lbl(v, " · ".join(stats.slice(0, 2 if w > 230.0 else 1)) if stats.size() else it.desc, 12, TEXT if fits else DIM)
	sl.clip_text = true
	var status := "✔ FITTED" if owned and it.family != "consumable" else ("⚙ %d" % price)
	var col := GOOD if owned else (GOLD if why == "" else (BAD if why == "Not enough scrap" else DIM))
	_lbl(v, status, 15, col, true)
	return card


func _card_input(e: InputEvent, id: String) -> void:
	if e is InputEventMouseButton and e.pressed:
		if e.button_index == MOUSE_BUTTON_RIGHT or e.double_click:
			selected = id
			_try_buy(id)
		elif e.button_index == MOUSE_BUTTON_LEFT:
			selected = id
			refresh()


# --------------------------------------------------------------------------------------------
# Details + hardpoints
# --------------------------------------------------------------------------------------------

func _fill_detail() -> void:
	for c in _detail.get_children():
		c.queue_free()
	var p = game.player
	var id := selected
	var it: Dictionary = D.ITEMS[id]
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	_detail.add_child(top)
	var icon := ItemIcon.new()
	icon.family = it.family
	icon.tier = int(it.tier)
	icon.item_id = id
	icon.dim = not p.fits_platform(id)
	icon.custom_minimum_size = Vector2(96, 96)
	top.add_child(icon)
	var tv := VBoxContainer.new()
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(tv)
	var nl := _lbl(tv, it.name, 22, GOLD, true)
	nl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lbl(tv, ("Tier %s · " % ["—", "I", "II", "III"][int(it.tier)]) + D.FAMILY_NAMES[it.family], 14, FAMILY_COLORS[it.family])
	var d := _lbl(_detail, it.desc, 15, TEXT)
	d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if it.stats.size() > 0:
		_detail.add_child(_rule())
		for k in it.stats:
			var row := HBoxContainer.new()
			_detail.add_child(row)
			var a := _lbl(row, STAT_NAMES.get(k, k), 15, TEXT)
			a.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			_lbl(row, fmt_stat(k, it.stats[k]), 16, GOOD, true)
	_detail.add_child(_rule())
	var from: String = it.get("from", "")
	if from != "":
		var have: bool = from in p.items
		_lbl(_detail, "Upgrades %s%s" % [D.ITEMS[from].name, ("  (owned: −⚙%d)" % int(D.ITEMS[from].cost)) if have else ""], 14, GOOD if have else DIM).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var into: Array = []
	for oid in D.ITEM_ORDER:
		if D.ITEMS[oid].get("from", "") == id:
			into.append(D.ITEMS[oid].name)
	if into.size() > 0:
		_lbl(_detail, "Upgrades into: " + ", ".join(into), 14, DIM).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if it.family == "consumable" and D.CONSUMABLE_KEYS.has(id) and D.CONSUMABLE_KEYS[id] != "":
		_lbl(_detail, "Use with key %s or by clicking it in your item bar." % D.CONSUMABLE_KEYS[id], 14, DIM).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_detail.add_child(spacer)
	var why: String = p.can_buy(id)
	if why != "":
		var w := _lbl(_detail, why, 15, BAD if why == "Not enough scrap" else DIM)
		w.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		w.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var buy := _btn(_detail, "BUY   ⚙ %d" % p.price_for(id), func(): _try_buy(id), 22)
	buy.custom_minimum_size = Vector2(0, 56)
	buy.disabled = why != ""
	if why == "":
		buy.add_theme_stylebox_override("normal", _box(Color(0.3, 0.2, 0.06, 1), GOLD, 8, 2))
		buy.add_theme_color_override("font_color", Color(1.0, 0.9, 0.6))


func _fill_slots() -> void:
	for c in _slots.get_children():
		c.queue_free()
	var p = game.player
	for i in D.MAX_ITEMS:
		var b := Button.new()
		b.custom_minimum_size = Vector2(138, 48)
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_override("font", hud.font)
		b.add_theme_font_size_override("font_size", 13)
		b.clip_text = true
		if i < p.items.size():
			var it: Dictionary = D.ITEMS[p.items[i]]
			b.text = it.name
			b.tooltip_text = "Sell for ⚙%d" % int(it.cost * 0.6)
			b.add_theme_color_override("font_color", FAMILY_COLORS[it.family].lerp(TEXT, 0.4))
			b.add_theme_stylebox_override("normal", _box(Color(0.12, 0.085, 0.055, 0.95), FAMILY_COLORS[it.family].darkened(0.3), 6, 1))
			b.add_theme_stylebox_override("hover", _box(Color(0.25, 0.08, 0.06, 0.95), BAD, 6, 1))
			var idx := i
			b.pressed.connect(func(): _sell(idx))
		else:
			b.text = "— empty —"
			b.disabled = true
			b.add_theme_stylebox_override("disabled", _box(Color(0.05, 0.04, 0.03, 0.7), Color(0.3, 0.25, 0.2, 0.4), 6, 1))
		_slots.add_child(b)


func _try_buy(id: String) -> void:
	var p = game.player
	var why: String = p.can_buy(id)
	if why != "":
		hud.toast(why)
		if game.get("sfx"):
			game.sfx.ui("ui_error", -8.0)
		refresh()
		return
	if p.buy(id):
		if game.get("sfx"):
			game.sfx.ui("coins", -4.0)
			game.sfx.ui("latch", -6.0, 0.9)
		if id == "lantern":
			hud.toast("Watch-lantern charge added")
		else:
			hud.upgrade_popup.show_item(p, id)
	refresh()


func _sell(i: int) -> void:
	var p = game.player
	if not game.in_fountain(p) and p.alive:
		hud.toast("Return to your dropship to sell")
		return
	p.sell(i)
	if game.get("sfx"):
		game.sfx.ui("coins", -6.0, 0.85)
	refresh()


func _set_category(cat: String) -> void:
	category = cat
	selected = ""
	refresh()


# --------------------------------------------------------------------------------------------
# Small helpers
# --------------------------------------------------------------------------------------------

func _box(bg: Color, edge: Color, radius: int, border: int) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = edge
	s.set_corner_radius_all(radius)
	s.set_border_width_all(border)
	s.content_margin_left = 10
	s.content_margin_right = 10
	s.content_margin_top = 8
	s.content_margin_bottom = 8
	return s


func _lbl(parent: Node, text: String, size: int, col: Color, serif: bool = false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", hud.serif if serif and hud.serif else hud.font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


func _btn(parent: Node, text: String, cb: Callable, size: int) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_override("font", hud.font)
	b.add_theme_font_size_override("font_size", size)
	b.add_theme_color_override("font_color", TEXT)
	b.add_theme_color_override("font_hover_color", GOLD)
	b.add_theme_stylebox_override("normal", _box(Color(0.12, 0.085, 0.055, 0.95), Color(0.5, 0.38, 0.22, 0.7), 6, 1))
	b.add_theme_stylebox_override("hover", _box(Color(0.18, 0.13, 0.08, 0.98), GOLD, 6, 1))
	b.add_theme_stylebox_override("pressed", _box(Color(0.24, 0.17, 0.09, 1), GOLD, 6, 1))
	b.add_theme_stylebox_override("disabled", _box(Color(0.07, 0.06, 0.05, 0.9), Color(0.3, 0.27, 0.22, 0.5), 6, 1))
	b.pressed.connect(cb)
	parent.add_child(b)
	return b


func _rule() -> Control:
	var r := ColorRect.new()
	r.color = Color(0.72, 0.52, 0.26, 0.35)
	r.custom_minimum_size = Vector2(0, 1)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


## Container that draws brass connector lines between parts and their upgrades.
class TreeView extends Control:
	var shop
	var cards := {}

	func _process(_d: float) -> void:
		queue_redraw()

	func _draw() -> void:
		for id in cards:
			var from: String = D.ITEMS[id].get("from", "")
			if from == "" or not cards.has(from):
				continue
			var a: Control = cards[from]
			var b: Control = cards[id]
			if not is_instance_valid(a) or not is_instance_valid(b):
				continue
			var p0 := a.get_global_rect().position - get_global_rect().position + Vector2(a.size.x, a.size.y * 0.5)
			var p1 := b.get_global_rect().position - get_global_rect().position + Vector2(0, b.size.y * 0.5)
			var owned: bool = from in shop.game.player.items
			var col := Color(0.55, 0.9, 0.5, 0.9) if owned else Color(0.85, 0.64, 0.32, 0.7)
			var mx := (p0.x + p1.x) * 0.5
			draw_polyline(PackedVector2Array([p0, Vector2(mx, p0.y), Vector2(mx, p1.y), p1]), col, 3.0, true)
			draw_circle(p0, 4.0, col)
			draw_colored_polygon(PackedVector2Array([p1, p1 + Vector2(-9, -6), p1 + Vector2(-9, 6)]), col)


## Procedural item glyph: family symbol on a brass medallion, with tier pips.
class ItemIcon extends Control:
	var family := "core"
	var tier := 1
	var item_id := ""
	var dim := false

	func _draw() -> void:
		var c := size * 0.5
		var r := minf(size.x, size.y) * 0.5 - 2.0
		var fc: Color = FAMILY_COLORS.get(family, GOLD)
		if dim:
			fc = fc.lerp(Color(0.4, 0.4, 0.4), 0.7)
		draw_circle(c, r, Color(0.06, 0.045, 0.03))
		draw_circle(c, r - 3.0, fc.darkened(0.72))
		draw_arc(c, r - 1.5, 0, TAU, 48, Color(0.85, 0.64, 0.32) if not dim else Color(0.4, 0.37, 0.33), 3.0, true)
		# Rivets round the rim.
		for k in 8:
			var a := TAU * k / 8.0
			draw_circle(c + Vector2(cos(a), sin(a)) * (r - 1.5), 1.6, Color(1.0, 0.85, 0.5, 0.9))
		var s := r * 0.55
		var w := maxf(2.0, r * 0.09)
		match family:
			"plating":
				var pts := PackedVector2Array([c + Vector2(-s, -s * 0.8), c + Vector2(s, -s * 0.8), c + Vector2(s * 0.85, s * 0.2), c + Vector2(0, s), c + Vector2(-s * 0.85, s * 0.2)])
				draw_colored_polygon(pts, fc.darkened(0.25))
				pts.append(pts[0])
				draw_polyline(pts, fc, w, true)
				draw_line(c + Vector2(0, -s * 0.8), c + Vector2(0, s), fc.lightened(0.2), w * 0.6)
			"melee":
				for sgn in [-1.0, 1.0]:
					draw_line(c + Vector2(-s * sgn, s), c + Vector2(s * 0.8 * sgn, -s), fc, w * 1.4, true)
					draw_line(c + Vector2(-s * 0.55 * sgn, s * 0.35), c + Vector2(-s * 0.05 * sgn, s * 0.75), fc.lightened(0.3), w, true)
			"ballistic":
				draw_arc(c, s * 0.75, 0, TAU, 32, fc, w, true)
				draw_circle(c, w, fc)
				for k in 4:
					var a := TAU * k / 4.0
					draw_line(c + Vector2(cos(a), sin(a)) * s * 0.35, c + Vector2(cos(a), sin(a)) * s * 1.1, fc, w, true)
			"energy":
				draw_colored_polygon(PackedVector2Array([c + Vector2(s * 0.2, -s), c + Vector2(-s * 0.55, s * 0.1), c + Vector2(-s * 0.05, s * 0.1), c + Vector2(-s * 0.25, s), c + Vector2(s * 0.55, -s * 0.15), c + Vector2(s * 0.05, -s * 0.15)]), fc)
			"servo":
				var pts2 := PackedVector2Array()
				for k in 24:
					var a := TAU * k / 24.0
					var rr := s * (0.95 if (k / 2) % 2 == 0 else 0.72)
					pts2.append(c + Vector2(cos(a), sin(a)) * rr)
				draw_colored_polygon(pts2, fc.darkened(0.15))
				draw_circle(c, s * 0.32, fc.darkened(0.72))
			"mobility":
				for k in 3:
					var y := (k - 1) * s * 0.55
					draw_colored_polygon(PackedVector2Array([c + Vector2(-s, y - s * 0.12), c + Vector2(s * 0.6, y - s * 0.25), c + Vector2(s, y), c + Vector2(s * 0.6, y + s * 0.25), c + Vector2(-s, y + s * 0.12)]), fc.darkened(k * 0.15))
			"aux":
				if item_id == "aux_blood":
					draw_colored_polygon(PackedVector2Array([c + Vector2(0, -s), c + Vector2(s * 0.7, s * 0.3), c + Vector2(s * 0.45, s * 0.85), c + Vector2(-s * 0.45, s * 0.85), c + Vector2(-s * 0.7, s * 0.3)]), fc)
				elif item_id == "aux_siphon":
					for k in 3:
						draw_arc(c, s * (0.35 + 0.27 * k), 0.4 + k, 0.4 + k + 4.2, 24, fc, w, true)
					draw_circle(c, w * 1.3, fc.lightened(0.3))
				else:
					for k in 8:
						var a := TAU * k / 8.0
						draw_line(c + Vector2(cos(a), sin(a)) * s * 0.45, c + Vector2(cos(a), sin(a)) * s * 1.05, fc, w * 1.2, true)
					draw_circle(c, s * 0.42, fc.darkened(0.2))
			"core":
				draw_circle(c, s * 0.45, fc)
				draw_arc(c, s * 0.85, 0, TAU, 32, fc.lightened(0.2), w * 0.7, true)
				draw_set_transform(c, 0.9, Vector2(1.0, 0.35))
				draw_arc(Vector2.ZERO, s * 0.95, 0, TAU, 32, fc, w * 0.7, true)
				draw_set_transform(Vector2.ZERO)
			_:
				# Consumables: flask / lantern / kit.
				if item_id == "lantern":
					draw_rect(Rect2(c + Vector2(-s * 0.45, -s * 0.55), Vector2(s * 0.9, s * 1.1)), fc.darkened(0.2))
					draw_circle(c, s * 0.3, Color(1.0, 0.85, 0.45))
					draw_line(c + Vector2(-s * 0.3, -s * 0.85), c + Vector2(s * 0.3, -s * 0.85), fc, w, true)
				elif item_id == "repair":
					draw_rect(Rect2(c + Vector2(-s * 0.8, -s * 0.5), Vector2(s * 1.6, s * 1.0)), fc.darkened(0.3))
					draw_rect(Rect2(c + Vector2(-s * 0.15, -s * 0.4), Vector2(s * 0.3, s * 0.8)), Color(1, 1, 1))
					draw_rect(Rect2(c + Vector2(-s * 0.4, -s * 0.15), Vector2(s * 0.8, s * 0.3)), Color(1, 1, 1))
				else:
					var liquid := Color(0.4, 0.7, 1.0) if item_id == "tonic" else Color(1.0, 0.45, 0.2)
					draw_circle(c + Vector2(0, s * 0.25), s * 0.6, liquid)
					draw_rect(Rect2(c + Vector2(-s * 0.2, -s * 0.9), Vector2(s * 0.4, s * 0.7)), fc.darkened(0.2))
		# Tier pips.
		for k in tier:
			var pc := c + Vector2((k - (tier - 1) * 0.5) * 9.0, r - 9.0)
			draw_circle(pc, 3.2, Color(0, 0, 0))
			draw_circle(pc, 2.4, Color(1.0, 0.82, 0.4))
