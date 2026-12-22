extends "res://scripts/unit.gd"
## Player-or-bot controlled mech: levels 1-18, Q/W/E/R ranks, energy, platform upgrades.

const Abilities = preload("res://scripts/abilities.gd")
const Steam = preload("res://scripts/steam.gd")
const MECH_SHADER := preload("res://shaders/mech_steam.gdshader")
const Parts = preload("res://scripts/platform_parts.gd")
const Kits = preload("res://scripts/kits.gd")
const Hardware = preload("res://scripts/hardware.gd")
const Chassis = preload("res://scripts/chassis.gd")
const RobotRig = preload("res://scripts/robot_rig.gd")

var chassis   # tracked / hover platform replacing the legs (null for walkers)
var rig       # humanoid automaton rig (robot_rig.gd) for "rig": "robot" heroes
var channel_t := 0.0            # rooted while channelling (Longshot)
var recast := {}                # slot -> {t, pos, beacon}: pending second cast (Phase Anchor)

## Bone names the mech parts/hardware use, mapped onto the humanoid robot skeleton.
const BONE_ALIAS := {"Chest": "Torso_2", "Torso": "Torso_2", "Head": "Head_2", "Neck": "Neck", "Hips": "Hips"}

var hardware := {}   # family -> part entry in `parts`
const HW_SCALE := 0.55   # shop bolt-on size relative to the old full-size build
const HW_REACH := 0.82   # and how far out from its bone it mounts

var parts: Array = []
var skeleton: Skeleton3D
var _part_t := 0.0

var exhaust: Node3D
var exhaust_fx: GPUParticles3D

const SLOTS := ["Q", "W", "E", "R"]

var hero_id := ""
var spec: Dictionary = {}
var level := 1
var xp := 0
var gold := D.START_GOLD
var _gold_acc := 0.0           # passive scrap earned but not yet a whole piece
var skill_points := 1
var ranks := {"Q": 0, "W": 0, "E": 0, "R": 0}
var cds := {"Q": 0.0, "W": 0.0, "E": 0.0, "R": 0.0}
var energy := 0.0
var max_energy := 0.0
var energy_regen := 6.0
var cdr := 0.0
var items: Array = []           # item ids (max 6)
var kills := 0
var deaths := 0
var assists := 0
var cs := 0
var respawn_t := 0.0
var recall_t := -1.0
var active_cd := {}
var is_player := false
var remote_peer := 0            # online: the friend who drives this hero (host side), else 0
var role := "mid"
var bot = null                  # bot brain (bot.gd) or null
var dash = null                 # {from, to, t, dur, on_end: Callable}
var dash_marks := {}            # target instance id -> game time of its first full dash hit
var repair_t := 0.0
var bonus := {}                 # summed item stats
var spawn_point := Vector3.ZERO

var _anim_state := ""
var _idle := "Idle"
var _run := "Run"
var _attack := "Shoot"
var _model_scale := 0.6
var _slim := 1.0   # < 1 narrows the hull (and the parts' sideways offsets) for slender heroes


func setup_hero(id: String, t: int, g: Node) -> void:
	hero_id = id
	spec = D.HEROES[id]
	windup_frac = float(spec.get("windup", 0.3))
	for ab in spec.abilities.values():
		if ab.kind == "rewind":
			_rewind_rec = 0.0
	team = t
	kind = Kind.HERO
	display_name = spec.name
	melee = spec.melee
	ghosts_minions = bool(spec.get("ghosts_minions", false))
	radius = 1.3
	height = 4.4
	sight = 20.0
	projectile_speed = 55.0
	gold_value = 300
	xp_value = 200
	_attack = spec.anim_attack
	_run = spec.anim_run
	_model_scale = spec.scale
	_slim = float(spec.get("slim", 1.0))
	recompute()
	hp = max_hp
	energy = max_energy
	setup(g)
	_build_model()


func _build_robot() -> void:
	var scene: PackedScene = load("res://assets/robots/%s.glb" % spec.model)
	model = scene.instantiate()
	add_child(model)
	rig = RobotRig.new(self, model)
	skeleton = rig.skeleton
	parts = Kits.build(self) if Kits.has_kit(self) else Parts.build(self)
	_add_greebles()
	collect_flash_meshes()
	exhaust = Node3D.new()
	add_child(exhaust)
	anim = model.find_children("*", "AnimationPlayer", true, false)[0]
	anim.process_priority = 0
	for n in ["Idle", "Running", "Walking"]:
		if anim.has_animation(n):
			anim.get_animation(n).loop_mode = Animation.LOOP_LINEAR
	_play("Idle", 0.2)
	var strip := OmniLight3D.new()
	strip.light_color = D.TEAM_COLORS[team]
	strip.light_energy = 1.2
	strip.omni_range = 4.5
	strip.position = Vector3(0, 1.2, 0)
	strip.shadow_enabled = false
	add_child(strip)


func _bone(n: String) -> int:
	if skeleton == null:
		return -1
	var bi := skeleton.find_bone(n)
	if bi < 0 and BONE_ALIAS.has(n):
		bi = skeleton.find_bone(BONE_ALIAS[n])
	return bi


func _build_model() -> void:
	if spec.get("rig", "") == "robot":
		_build_robot()
		return
	if spec.get("rig", "") == "custom":
		_build_custom()
		return
	var scene: PackedScene = load("res://assets/mechs/%s.fbx" % spec.model)
	model = scene.instantiate()
	model.scale = Vector3(_slim, 1.0, _slim) * _model_scale
	add_child(model)
	var tex: Texture2D = load("res://assets/mechs/%s_Texture.png" % spec.model)
	var mat := ShaderMaterial.new()
	mat.shader = MECH_SHADER
	mat.set_shader_parameter("albedo_tex", tex)
	Steam.Tex.detail(mat)
	var tc: Color = D.TEAM_COLORS[team]
	mat.set_shader_parameter("enamel", D.TEAM_ENAMEL[clampi(team, 0, 2)])
	mat.set_shader_parameter("team_glow", tc)
	Parts.apply_palette(mat, spec.frame, team)
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).material_override = mat
	var sks := model.find_children("*", "Skeleton3D", true, false)
	if sks.size() > 0:
		skeleton = sks[0]
		if spec.has("chassis"):
			chassis = Chassis.new(model, spec.chassis, team, self)
		parts = Kits.build(self) if Kits.has_kit(self) else Parts.build(self)
		_hide_offhand()
		_add_greebles()
	collect_flash_meshes()
	_add_ambience(tc)


## Exhaust steam, running lamps and looping animations shared by the walking mechs.
func _add_ambience(tc: Color) -> void:
	# Steam exhaust venting from the mech's back; puffs harder while moving.
	exhaust = Node3D.new()
	add_child(exhaust)
	exhaust_fx = Steam.steam(exhaust, Vector3(0, height * 0.78, -0.7), 0.55, 0.25, Vector3(0, 0, -0.4))
	# Running lamp: a soft warm light so the mech reads in dark jungle.
	var hl := OmniLight3D.new()
	hl.light_color = Color(1.0, 0.8, 0.55).lerp(tc, 0.25)
	hl.light_energy = 1.4
	hl.omni_range = 8.0
	hl.omni_attenuation = 1.4
	hl.position = Vector3(0, height + 1.5, 0.6)
	exhaust.add_child(hl)
	anim = model.find_children("*", "AnimationPlayer", true, false)[0]
	for n in ["Idle", "Run", "Run_Holding", "Walk", "Walk_Holding", "Run_Tall"]:
		if anim.has_animation(n):
			anim.get_animation(n).loop_mode = Animation.LOOP_LINEAR
	_play("Idle", 0.2)
	# Team-coloured hard-light strip so mechs read at a glance under the same textures.
	var strip := OmniLight3D.new()
	strip.light_color = D.TEAM_COLORS[team]
	strip.light_energy = 1.4
	strip.omni_range = 4.5
	strip.position = Vector3(0, 1.2, 0)
	strip.shadow_enabled = false
	add_child(strip)


## A mech modelled and animated for this game (tools/models/<name>.py): it keeps its own
## materials, so there is no pack texture, palette or bolt-on greebling.
var _flash_overlay: StandardMaterial3D

func _build_custom() -> void:
	model = (load("res://assets/mechs/%s.glb" % spec.model) as PackedScene).instantiate()
	add_child(model)
	skeleton = model.find_children("*", "Skeleton3D", true, false)[0]
	var tc: Color = D.TEAM_COLORS[team]
	var stripe := StandardMaterial3D.new()
	stripe.albedo_color = tc
	stripe.emission_enabled = true
	stripe.emission = tc
	stripe.emission_energy_multiplier = 0.5
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		for i in m.mesh.get_surface_count():
			var sm := m.mesh.surface_get_material(i)
			if sm and sm.resource_name == "team":
				m.set_surface_override_material(i, stripe)
	# Light spilling from the visor and both knee lamps.
	for l in [["Head", Vector3(0, 0.34, 0.65), 1.3, 3.0], ["LowerLeg.L", Vector3(0, 0, 0.85), 1.1, 2.4], ["LowerLeg.R", Vector3(0, 0, 0.85), 1.1, 2.4]]:
		var att := BoneAttachment3D.new()
		var bi := _bone(l[0])
		att.bone_name = skeleton.get_bone_name(bi)
		skeleton.add_child(att)
		var lamp := OmniLight3D.new()
		lamp.light_color = Color(1.0, 0.48, 0.06)
		lamp.light_energy = l[2]
		lamp.omni_range = l[3]
		lamp.position = l[1]
		att.add_child(lamp)
	parts = []
	collect_flash_meshes()
	_add_ambience(tc)


## The mech-pack shader flashes through an instance uniform; custom models use an overlay.
func _set_flash(v: float) -> void:
	if spec.get("rig", "") != "custom":
		super._set_flash(v)
		return
	if _flash_overlay == null:
		_flash_overlay = StandardMaterial3D.new()
		_flash_overlay.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_flash_overlay.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_flash_overlay.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_flash_overlay.albedo_color = Color(1.0, 0.85, 0.7, clampf(v, 0.0, 1.0) * 0.35)
	for mi in _flash_meshes:
		if is_instance_valid(mi):
			mi.material_overlay = _flash_overlay if v > 0.02 else null


func _play(n: String, blend: float = 0.15, speed: float = 1.0) -> void:
	if anim == null or not anim.has_animation(n):
		return
	if _anim_state == n and anim.is_playing():
		anim.speed_scale = speed
		return
	_anim_state = n
	anim.play(n, blend)
	anim.speed_scale = speed


func _play_idle() -> void:
	if dash == null:
		_play(_idle)


func _play_move() -> void:
	_play(_run, 0.15, clampf(speed_now() / 9.0, 0.8, 1.6))


func _play_attack() -> void:
	var length := 0.6
	if anim and anim.has_animation(_attack):
		length = anim.get_animation(_attack).length
	_anim_state = ""
	_play(_attack, 0.08, clampf(length * attack_speed * 1.2, 0.8, 3.5))


# ---------------------------------------------------------------------------------------------
# Stats
# ---------------------------------------------------------------------------------------------

func recompute() -> void:
	if game != null and game.net.is_client():
		return   # a client's stats come from the host (net_apply_detail)
	var L := float(level - 1)
	bonus = {"hp": 0.0, "ad": 0.0, "ap": 0.0, "armor": 0.0, "as": 0.0, "speed": 0.0, "cdr": 0.0, "regen": 0.0, "energy": 0.0, "lifesteal": 0.0, "phys_vamp": 0.0, "spell_vamp": 0.0, "thorns": 0.0}
	for id in items:
		var st: Dictionary = D.ITEMS[id].stats
		for k in st:
			bonus[k] = bonus.get(k, 0.0) + float(st[k])
	for fk in D.FLASKS:
		if buffs.has(fk):
			for k in D.FLASKS[fk].stats:
				bonus[k] = bonus.get(k, 0.0) + float(D.FLASKS[fk].stats[k])
	var ratio := hp / max_hp if max_hp > 0 else 1.0
	max_hp = spec.hp + spec.hp_lvl * L + bonus.hp
	ad = spec.ad + spec.ad_lvl * L + bonus.ad
	ap = bonus.ap
	if buffs.has("draught"):
		ad += 20.0
		ap += 35.0
	armor = spec.armor + spec.armor_lvl * L + bonus.armor
	var as_bonus: float = spec.as_lvl * L + bonus["as"]
	var haste_move := 0.0
	if buffs.has("haste"):
		as_bonus += buffs.haste.as_bonus
		haste_move = buffs.haste.move
	if buffs.has("clamps"):
		haste_move += float(buffs.clamps.move)
	if buffs.has("tonic_haste"):
		haste_move += float(buffs.tonic_haste.move)
	if buffs.has("power_cell"):
		as_bonus += 0.15
	attack_speed = minf(2.5, spec["as"] * (1.0 + as_bonus))
	attack_range = spec.range
	move_speed = (spec.speed + bonus.speed) * (1.0 + haste_move)
	hp_regen = spec.regen * (1.0 + 0.08 * L) + bonus.regen + (6.0 if buffs.has("power_cell") else 0.0)
	max_energy = spec.energy + spec.energy_lvl * L + bonus.energy
	energy_regen = 5.0 + 0.4 * L
	cdr = minf(0.4, bonus.cdr + (0.1 if buffs.has("power_cell") else 0.0))
	lifesteal = bonus.lifesteal
	phys_vamp = bonus.phys_vamp
	spell_vamp = bonus.spell_vamp
	thorns = minf(0.5, bonus.thorns)
	if alive:
		hp = clampf(ratio * max_hp, 1.0, max_hp)


func _on_buff_end(_k: String) -> void:
	if _k == "turret_mode":
		root_t = 0.0
		cds["W"] = cooldown_of("W")
		for n in get_meta("brace_fx", []):
			if is_instance_valid(n):
				n.queue_free()
		remove_meta("brace_fx")
	recompute()


var attack_move := false
var shown_target = null   # what the UI shows as targeted (clients: set on click, then from the host)
var ignored = null   # unit the player marked "don't touch" (Shift + right-click): skipped by auto-attack

## Player mechs auto-acquire like League: when idle (or attack-moving) shoot the nearest enemy
## in range. Bots choose targets in bot.gd.
func _think(_delta: float) -> void:
	if not (is_player or remote_peer != 0) or target != null:
		return
	if has_goal and not attack_move:
		return
	if ignored != null and (not is_instance_valid(ignored) or not ignored.alive):
		ignored = null
	var best = null
	var bd := INF
	for o in game.nearby_units(global_position, attack_range + 6.0):
		if not can_target(o) or o == ignored:
			continue
		var d := edge_dist(o)
		var lim := attack_range + (4.0 if attack_move else 0.5)
		if d <= lim and d < bd:
			bd = d
			best = o
	if best != null:
		target = best
		has_goal = false
		attack_move = false


func xp_to_next() -> int:
	return D.XP_CURVE[level - 1] if level < D.MAX_LEVEL else 0


func gain_xp(amount: int) -> void:
	if level >= D.MAX_LEVEL:
		return
	xp += amount
	while level < D.MAX_LEVEL and xp >= xp_to_next():
		xp -= xp_to_next()
		level += 1
		skill_points += 1
		recompute()
		if spec.get("dual_level", 0) > 0 and level >= int(spec.dual_level):
			unlock_offhand()
		hp = minf(max_hp, hp + spec.hp_lvl)
		energy = minf(max_energy, energy + spec.energy_lvl)
		game.on_level_up(self)
	if level >= D.MAX_LEVEL:
		xp = 0


func max_rank(slot: String) -> int:
	return D.ULT_MAX_RANK if slot == "R" else D.BASIC_MAX_RANK


## League rules: basic abilities can't exceed ceil(level/2); R unlocks at 6/11/16.
func can_rank_up(slot: String) -> bool:
	if skill_points <= 0 or ranks[slot] >= max_rank(slot):
		return false
	if slot == "R":
		return level >= D.ULT_LEVELS[ranks.R]
	return ranks[slot] < int(ceil(level / 2.0))


func rank_up(slot: String) -> bool:
	if net_remote():
		if can_rank_up(slot):
			game.net.send_cmd("rank", [slot])
			return true
		return false
	if not can_rank_up(slot):
		return false
	ranks[slot] += 1
	skill_points -= 1
	return true


func ability(slot: String) -> Dictionary:
	return spec.abilities[slot]


func ability_value(slot: String, key: String, default = 0.0):
	var a: Dictionary = spec.abilities[slot]
	if not a.has(key):
		return default
	var v = a[key]
	if v is Array:
		return v[clampi(ranks[slot] - 1, 0, v.size() - 1)]
	return v


func cooldown_of(slot: String) -> float:
	return float(ability_value(slot, "cd", 10.0)) * (1.0 - cdr)


func can_cast(slot: String) -> bool:
	if not alive or is_stunned() or dash != null or silence_t > 0.0 or channel_t > 0.0:
		return false
	if recast.has(slot):
		return true
	if ranks[slot] <= 0 or cds[slot] > 0.0:
		return false
	return energy >= float(spec.abilities[slot].get("cost", 0))


## Online client: this hero is the one I drive, so my orders go to the host instead of running here.
func net_remote() -> bool:
	var nm = game.get("net") if game != null else null
	return nm != null and nm.is_client() and self == game.player


func cast(slot: String, point: Vector3, unit = null) -> bool:
	if not can_cast(slot):
		return false
	if net_remote():
		game.net.send_cmd("cast", [slot, point, unit.net_id if unit != null else -1])
		return true
	cancel_recall()
	if recast.has(slot):
		Abilities.recast(self, slot)
		cds[slot] = cooldown_of(slot)
		game.on_ability_cast(self, slot)
		if game.net.is_host():
			game.net.ev("cast", [net_id, slot, point, unit.net_id if unit != null else -1])
		return true
	var ok: bool = Abilities.cast(self, slot, point, unit)
	if ok and game.net.is_host():
		game.net.ev("cast", [net_id, slot, point, unit.net_id if unit != null else -1])
	if ok:
		energy -= float(spec.abilities[slot].get("cost", 0))
		cds[slot] = cooldown_of(slot)
		if has_meta("hold_cd"):
			remove_meta("hold_cd")
			cds[slot] = 0.0
		if has_meta("execute_reset"):
			remove_meta("execute_reset")
			cds[slot] = 0.5
		if recast.has(slot):
			cds[slot] = 0.3   # second press available almost immediately
		game.on_ability_cast(self, slot)
	return ok


## A client replays a cast the host already resolved: same effects and sounds, no cost or damage.
func cast_visual(slot: String, point: Vector3, unit = null) -> void:
	if not alive or not spec.abilities.has(slot):
		return
	if recast.has(slot):
		Abilities.recast(self, slot)
	else:
		Abilities.cast(self, slot, point, unit)
	_kick = 1.0
	game.on_ability_cast(self, slot)


## A pending recast ran out (or was jammed): the ability goes on its full cooldown.
func end_recast(slot: String) -> void:
	if not recast.has(slot):
		return
	var r: Dictionary = recast[slot]
	recast.erase(slot)
	if r.has("beacon") and is_instance_valid(r.beacon):
		(r.beacon as Node).queue_free()
	cds[slot] = maxf(0.5, cooldown_of(slot) - float(spec.abilities[slot].get("window", 0.0)))


func silence(t: float) -> void:
	silence_t = maxf(silence_t, t)
	channel_t = 0.0
	for s in recast.keys():
		end_recast(s)


func apply_slow(amt: float, t: float) -> void:
	if buffs.has("clamps"):
		return
	super.apply_slow(amt, t)


func apply_root(t: float) -> void:
	super.apply_root(t)
	dash = null
	cancel_recall()


# ---------------------------------------------------------------------------------------------
# Items
# ---------------------------------------------------------------------------------------------

func fits_platform(item_id: String) -> bool:
	var it: Dictionary = D.ITEMS[item_id]
	if it.family == "consumable":
		return true
	return it.family in D.FRAMES[spec.frame].families


func price_for(item_id: String) -> int:
	var it: Dictionary = D.ITEMS[item_id]
	var price: int = it.cost
	var from = it.get("from", "")
	if from != "" and from in items:
		price -= int(D.ITEMS[from].cost)
	return price


func can_buy(item_id: String) -> String:
	if not fits_platform(item_id):
		return "Doesn't fit the %s" % D.FRAMES[spec.frame].name.to_lower()
	if not game.in_fountain(self) and alive:
		return "Return to your dropship to refit"
	var it: Dictionary = D.ITEMS[item_id]
	if it.family != "consumable" and item_id in items:
		return "Already mounted"
	if item_id == "lantern":
		if game.wards.charges_of(self).n >= 3:
			return "Lantern rack full"
		return "Not enough scrap" if gold < it.cost else ""
	if game.time < float(it.get("min_time", 0.0)):
		return "On sale at %d:%02d" % [int(float(it.min_time)) / 60, int(float(it.min_time)) % 60]
	if it.get("needs_built", false) and not has_built_primary():
		return "Build a tier II+ damage or plating part first"
	var from_id = it.get("from", "")
	if it.family != "consumable":
		for other in items:
			if other != from_id and D.ITEMS[other].family == it.family:
				return "Hardpoint holds %s" % D.ITEMS[other].name
	var from = it.get("from", "")
	var slots_after := items.size() + (0 if from != "" and from in items else 1)
	if it.family == "consumable":
		slots_after = items.size() + (0 if item_id in items else 1)
	if slots_after > D.MAX_ITEMS:
		return "No free hardpoints"
	if gold < price_for(item_id):
		return "Not enough scrap"
	return ""


## True once a tier II+ part from a damage line (melee, ballistic, energy) or plating is mounted.
func has_built_primary() -> bool:
	for id in items:
		var o: Dictionary = D.ITEMS[id]
		if int(o.tier) >= 2 and str(o.family) in ["melee", "ballistic", "energy", "plating"]:
			return true
	return false


func buy(item_id: String) -> bool:
	if can_buy(item_id) != "":
		return false
	if net_remote():
		game.net.send_cmd("buy", [item_id])
		return true
	var it: Dictionary = D.ITEMS[item_id]
	gold -= price_for(item_id)
	if item_id == "lantern":
		game.wards.charges_of(self).n += 1
		return true
	var from = it.get("from", "")
	if from != "" and from in items:
		items[items.find(from)] = item_id
	else:
		items.append(item_id)
	recompute()
	mount_hardware(item_id)
	return true


## Bolt the item's hardware onto the mech (replacing a lower tier of the same family) and play the
## assembly morph. Consumables don't mount.
func mount_hardware(item_id: String) -> void:
	var it: Dictionary = D.ITEMS[item_id]
	var fam: String = it.family
	if fam == "consumable" or skeleton == null:
		return
	if Kits.handles(self, fam):
		# This platform's own kit grows instead of getting a generic bolt-on.
		if Kits.refresh(self) and visible and game.get("fx"):
			game.fx.blink(global_position + Vector3(0, height * 0.4, 0), Color(1.0, 0.75, 0.4))
		return
	_unmount(fam)
	var dev := Hardware.build(fam, int(it.tier), team, item_id)
	dev.top_level = true
	add_child(dev)
	var m := Hardware.mount_for(fam, skeleton)
	if chassis and String(m[0]).contains("Leg"):
		m = ["Torso", Vector3(1.25, -0.2, 0.3), Basis.from_euler(Vector3(0, 0, PI * 0.5))]
	# Bolt-ons read as equipment on the frame, not a second mech: built around 1.6x they
	# buried the hull, so shrink them and pull them in. Higher tiers are still visibly bigger.
	var fit: float = HW_SCALE + 0.05 * (int(it.tier) - 1)
	var off: Vector3 = m[1] * HW_REACH
	if spec.get("rig", "") == "custom":
		fit *= 0.85
	var entry := {"node": dev, "bone": m[0], "offset": off, "basis": m[2], "hw": fam, "kscale": fit}
	var spin := dev.find_child("HWSpin", true, false)
	if spin:
		entry["spin"] = spin
	parts.append(entry)
	hardware[fam] = entry
	update_parts(0.0)
	if visible:
		Hardware.assemble(dev, 1.4, 0.45)
		if game.get("fx"):
			game.fx.blink(global_position + Vector3(0, height * 0.4, 0), Color(1.0, 0.75, 0.4))
	collect_flash_meshes()


func _unmount(fam: String) -> void:
	if hardware.has(fam):
		var e: Dictionary = hardware[fam]
		parts.erase(e)
		if is_instance_valid(e.node):
			(e.node as Node).queue_free()
		hardware.erase(fam)


func _sync_hardware() -> void:
	Kits.refresh(self, false)
	var fams := {}
	for id in items:
		fams[D.ITEMS[id].family] = true
	for fam in hardware.keys():
		if not fams.has(fam):
			_unmount(fam)


## Click an active item: snare (melee) or a brief stun (power). Uses the attack target, or the
## nearest enemy in range.
func use_active(id: String) -> bool:
	if not alive or items.find(id) < 0 or not D.ITEMS.has(id):
		return false
	if net_remote():
		game.net.send_cmd("active", [id])
		return true
	var it: Dictionary = D.ITEMS[id]
	if not it.has("active"):
		return false
	if float(active_cd.get(id, 0.0)) > 0.0:
		if is_player and game.get("hud"):
			game.hud.toast("Not ready")
		return false
	var rng := float(it.get("active_range", 6.0))
	var tgt = null
	if target != null and is_instance_valid(target) and target.alive and target.team != team and dist_to(target) <= rng + 0.5:
		tgt = target
	else:
		var best := rng
		for o in game.enemies_near(self, global_position, rng):
			if not o.alive or not o.targetable():
				continue
			var d := dist_to(o)
			if d <= best:
				best = d
				tgt = o
	if tgt == null:
		if is_player and game.get("hud"):
			game.hud.toast("No enemy in range")
		return false
	var dur := float(it.active_dur)
	var kind: String = it.active
	if kind == "snare":
		tgt.apply_root(dur)
		if game.get("sfx"):
			game.sfx.at("latch", tgt.global_position, -4.0, 0.9)
	elif kind == "stun":
		tgt.apply_stun(dur)
		if game.get("fx"):
			game.fx.blink(tgt.global_position + Vector3(0, tgt.height * 0.6, 0), Color(0.65, 0.85, 1.0))
		if game.get("sfx"):
			game.sfx.at("zap", tgt.global_position, -6.0, 1.2)
	else:
		return false
	active_cd[id] = float(it.active_cd)
	if is_player and game.get("hud"):
		game.hud.toast("%s" % it.name)
	return true


func sell(index: int) -> void:
	if index < 0 or index >= items.size() or not game.in_fountain(self):
		return
	if net_remote():
		game.net.send_cmd("sell", [index])
		return
	var id: String = items[index]
	gold += int(D.ITEMS[id].cost * 0.6)
	items.remove_at(index)
	recompute()
	_sync_hardware()


## Use a consumable from the item bar (repair kit / boiler tonic / overpressure draught).
func use_consumable(id: String) -> void:
	if net_remote():
		game.net.send_cmd("use", [id])
		return
	if id == "repair":
		use_repair()
		return
	var i := items.find(id)
	if i < 0 or not alive:
		return
	match id:
		"tonic":
			energy = minf(max_energy, energy + 150.0)
			hp = minf(max_hp, hp + 60.0)
		"draught":
			buffs["draught"] = {"t": 90.0}
		"flask_might", "flask_arcana", "flask_bulwark", "flask_swift":
			buffs[id] = {"t": D.FLASK_TIME}
		"ampoule":
			if game.has_method("heal"):
				game.heal(self, self, 220.0)
		_:
			return
	if game.get("sfx"):
		game.sfx.at("field" if id == "tonic" else "steam", global_position, -4.0, 1.2 if id == "tonic" else 0.8)
	items.remove_at(i)
	recompute()
	if game.get("fx"):
		game.fx.blink(global_position + Vector3(0, height * 0.5, 0), Color(0.5, 0.8, 1.0) if id == "tonic" else Color(1.0, 0.5, 0.2))


func use_repair() -> void:
	var i := items.find("repair")
	if i < 0 or repair_t > 0 or not alive:
		return
	if net_remote():
		game.net.send_cmd("use", ["repair"])
		return
	items.remove_at(i)
	repair_t = 10.0
	recompute()
	if game.get("sfx"):
		game.sfx.at("latch", global_position, -3.0)


# ---------------------------------------------------------------------------------------------
# Tick
# ---------------------------------------------------------------------------------------------

var _rewind_rec := -1.0   # >= 0 for heroes with Rewind: seconds until the next position sample

func _process(delta: float) -> void:
	if _rewind_rec >= 0.0:
		_rewind_rec -= delta
		if _rewind_rec <= 0.0:
			_rewind_rec = 0.1
			var hist: Array = get_meta("rewind_hist", [])
			var now := Time.get_ticks_msec() / 1000.0
			if alive:
				hist.append({"t": now, "pos": global_position, "hp": hp})
			while not hist.is_empty() and now - float(hist[0].t) > 3.6:
				hist.pop_front()
			set_meta("rewind_hist", hist)
	if chassis:
		chassis.update(delta)
	if rig:
		rig.update(delta)
	update_parts(delta)
	_sounds(delta)


var _last_pos := Vector3.INF
var _stride := 0.0
var _engine_on := false

## Footfalls for walkers; engine loops for tracked / hover platforms.
func _sounds(delta: float) -> void:
	var sfx = game.get("sfx") if game else null
	if sfx == null or delta <= 0.0:
		return
	var p := global_position
	var moved := 0.0 if _last_pos == Vector3.INF else Vector2(p.x - _last_pos.x, p.z - _last_pos.z).length()
	_last_pos = p
	if moved > 4.0:   # teleport (recall, revive, blink)
		moved = 0.0
	var spd := moved / delta
	if chassis:
		if not _engine_on:
			_engine_on = true
			if spec.chassis == "tracks":
				sfx.attach_loop(self, "loop_crawler", -9.0 if self == game.player else -14.0)
			else:
				sfx.attach_loop(self, "loop_gyro", -10.0 if self == game.player else -15.0)
		var lvl := clampf(spd / maxf(move_speed, 1.0), 0.0, 1.0)
		sfx.set_loop_level(self, (0.35 + 0.65 * lvl) if alive else 0.0)
		if spec.chassis == "tracks" and moved > 0.0:
			_stride += moved
			if _stride > 3.2:
				_stride = 0.0
				sfx.at("hit_light", p, -22.0, 0.55)   # tread links clattering
		return
	if not alive or moved <= 0.0 or spec.get("hover", false):
		return
	_stride += moved
	var stride_len := 2.6 * (_model_scale / 0.6)
	if _stride >= stride_len:
		_stride = 0.0
		sfx.at("step", p, -7.0 if self == game.player else -12.0, 1.15 - (_model_scale - 0.6) * 0.6, 0.1)


## Bolt-on platform parts follow a skeleton bone (position) and the hero's facing (rotation).
var _kick := 0.0
var _hover := 0.0   # 0 on the ground, 1 fully lifted on rocket feet
var launch_t := 0.0
var launch_dur := 0.7
var launch_h := 6.0   # 1 on the frame a shot or ability fires: kicks recoil parts back

## Sledge's hammer swing: wind back, slam down, hold, recover. Keyed off the `swing_t0` meta.
func _swing_angle() -> float:
	var t: float = game.time - float(get_meta("swing_t0", -9.0))
	if t < 0.0 or t > 0.8:
		return 0.0
	if t < 0.14:
		return lerpf(0.0, -0.6, smoothstep(0.0, 0.14, t))
	if t < 0.3:
		return lerpf(-0.6, 2.9, smoothstep(0.14, 0.3, t))
	if t < 0.45:
		return 2.9
	return lerpf(2.9, 0.0, smoothstep(0.45, 0.8, t))


## Steampunk detailing bolted onto the skeleton: a spinning gear at each knee and hip, a little
## steam vent at the joints, and a boot over each foot (replacing the pointed toe) on frames that
## wear them. Longbow instead gets a rocket nozzle under each foot.
func _add_greebles() -> void:
	if skeleton == null or spec.get("flyer", false):
		return
	var brass := Steam.brass(1.0)
	var iron := Steam.iron(1.0)
	var dark := Steam.metal(Color(0.05, 0.045, 0.04), 0.0, 0.9, 0.0, 0.4)
	var boots: bool = spec.frame in ["skirmish", "crawler", "dozer", "bulwark", "tracker", "forge", "mantlet"]
	var rockets: bool = spec.get("rocket_feet", false)
	for side in ["L", "R"]:
		var sgn := 1.0 if side == "L" else -1.0
		# Knee gear: a brass cog that spins while the mech walks.
		if _bone("LowerLeg." + side) >= 0:
			var gear := Node3D.new()
			add_child(gear)
			var cog := MeshInstance3D.new()
			cog.mesh = _cog(0.62, 0.16, 9)
			cog.material_override = brass
			cog.rotation.z = PI * 0.5
			gear.add_child(cog)
			Steam.cyl(gear, 0.16, 0.24, Vector3.ZERO, dark, 8).rotation.z = PI * 0.5
			var gk := 0.26 if _slim < 0.95 else 0.4
			parts.append({"node": gear, "bone": "LowerLeg." + side, "offset": Vector3(sgn * 0.3, 0.35, 0.0), "basis": Basis(), "spin": cog, "kscale": gk})
		# Hip vent: a small jet of steam at the top of the thigh.
		if _bone("UpperLeg." + side) >= 0:
			var vent := Node3D.new()
			add_child(vent)
			Steam.cyl(vent, 0.14, 0.26, Vector3(0, 0.15, 0), iron, 8)
			var puff := Steam.steam(vent, Vector3(0, 0.35, 0), 0.7, 0.4, Vector3(sgn * 0.5, 1.0, 0))
			puff.amount = 14
			parts.append({"node": vent, "bone": "UpperLeg." + side, "offset": Vector3(0.0, 0.9, 0.0), "basis": Basis()})
		if _bone("Foot." + side) < 0:
			continue
		var foot := Node3D.new()
		add_child(foot)
		if spec.get("hover", false):
			_rocket_boot(foot, iron, brass, dark)
			var jet := Steam.steam(foot, Vector3(0, -0.75, 0.05), 0.9, 0.45, Vector3(0, -2.6, 0))
			jet.name = "Flame"
			parts.append({"node": foot, "bone": "Foot." + side, "offset": Vector3(0.0, -0.05, 0.12), "basis": Basis(), "flame": jet, "kscale": 0.78})
		elif rockets:
			# A rocket nozzle under the sole, flame pointing down. Flyers get a bigger motor you can see.
			var sc := 1.8 if spec.get("flyer", false) else 1.0
			Steam.cyl(foot, 0.36 * sc, 0.55 * sc, Vector3(0, 0.0, 0), iron, 12, 0.35)
			Steam.band(foot, 0.42 * sc, Vector3(0, 0.24 * sc, 0), brass, 0.08)
			Steam.cyl(foot, 0.2 * sc, 0.3 * sc, Vector3(0, -0.35 * sc, 0), dark, 10, 0.4)
			Steam.sphere(foot, 0.45 * sc, Vector3(0, -0.7 * sc, 0), Steam.glow(Color(1.0, 0.45, 0.1), 6.0))
			var flame := Steam.steam(foot, Vector3(0, -0.9 * sc, 0), 2.2 if sc > 1.0 else 1.4, 0.8 if sc > 1.0 else 0.55, Vector3(0, -2.4, 0))
			flame.name = "Flame"
			parts.append({"node": foot, "bone": "Foot." + side, "offset": Vector3(0.0, -0.9 if sc > 1.0 else -0.35, 0.35 if sc > 1.0 else 0.05), "basis": Basis(), "flame": flame, "kscale": 2.2 if sc > 1.0 else 1.3})
		elif boots:
			# A chunky iron boot: sole plate, toe cap, heel and an ankle cuff, big enough to hide the toe.
			# Slender frames (Sledge) wear a smaller last so the boot matches the narrowed leg.
			var fit := _slim < 0.95
			var bw := 0.62 if fit else 0.85
			var bl := 1.05 if fit else 1.5
			Steam.box(foot, Vector3(bw, 0.14, bl), Vector3(0, 0.0, 0.16 if fit else 0.25), iron)
			Steam.box(foot, Vector3(bw * 0.9, 0.36, 0.48), Vector3(0, 0.22, 0.42), dark)
			Steam.box(foot, Vector3(bw * 0.92, 0.4, 0.42), Vector3(0, 0.24, -0.28), iron)
			Steam.band(foot, 0.32 if fit else 0.46, Vector3(0, 0.5, -0.16), brass, 0.07)
			parts.append({"node": foot, "bone": "Foot." + side, "offset": Vector3(0.0, -0.1 if fit else -0.22, 0.04 if fit else 0.1), "basis": Basis(), "kscale": 0.34 if fit else 1.0})


## A heavy rocket boot: armoured foot and shin cuff, twin thrusters and a hot exhaust cone.
func _rocket_boot(foot: Node3D, iron: Material, brass: Material, dark: Material) -> void:
	Steam.box(foot, Vector3(0.72, 0.34, 1.15), Vector3(0, 0.02, 0.14), iron)
	Steam.box(foot, Vector3(0.6, 0.22, 0.42), Vector3(0, 0.22, 0.46), dark)
	Steam.cyl(foot, 0.4, 0.66, Vector3(0, 0.46, -0.08), iron, 12, 0.34)
	Steam.band(foot, 0.43, Vector3(0, 0.74, -0.08), brass, 0.08)
	for x in [-0.45, 0.45]:
		Steam.cyl(foot, 0.14, 0.62, Vector3(x, 0.3, -0.2), brass, 8, 0.1)
		Steam.sphere(foot, 0.09, Vector3(x, -0.06, -0.2), Steam.glow(Color(1.0, 0.5, 0.1), 3.0))
	Steam.cyl(foot, 0.34, 0.2, Vector3(0, -0.24, 0.05), dark, 12, 0.24)
	Steam.cyl(foot, 0.04, 0.6, Vector3(0, -0.64, 0.05), Steam.glow(Color(1.0, 0.45, 0.08), 2.6), 10, 0.25)


func _cog(r: float, thick: float, teeth: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pts: PackedVector3Array = PackedVector3Array()
	for i in teeth:
		var a := TAU * float(i) / teeth
		var b := a + TAU / teeth * 0.5
		pts.append(Vector3(cos(a) * r * 0.72, 0, sin(a) * r * 0.72))
		pts.append(Vector3(cos(b) * r, 0, sin(b) * r))
	var n := pts.size()
	for i in n:
		var p0: Vector3 = pts[i]
		var p1: Vector3 = pts[(i + 1) % n]
		for y in [thick * 0.5, -thick * 0.5]:
			pass
		st.set_normal(Vector3.UP)
		st.add_vertex(Vector3(0, thick * 0.5, 0))
		st.add_vertex(p0 + Vector3(0, thick * 0.5, 0))
		st.add_vertex(p1 + Vector3(0, thick * 0.5, 0))
		st.set_normal(Vector3.DOWN)
		st.add_vertex(Vector3(0, -thick * 0.5, 0))
		st.add_vertex(p1 + Vector3(0, -thick * 0.5, 0))
		st.add_vertex(p0 + Vector3(0, -thick * 0.5, 0))
	return st.commit()


func update_parts(delta: float) -> void:
	if skeleton == null or parts.is_empty():
		return
	_part_t += delta
	if spec.get("hover", false) and alive:
		model.position.y = 1.15 + sin(_part_t * 2.4) * 0.14
	elif spec.get("flyer", false) and alive and dash == null:
		model.position.y = 0.0 if global_position.y > 0.5 else 0.9
	elif spec.get("rocket_feet", false) and alive and dash == null:
		_hover = move_toward(_hover, 1.0 if has_goal else 0.0, delta * 2.2)
		model.position.y = _hover * 1.3
	var yaw := Basis(Vector3.UP, model.global_rotation.y)
	for p in parts:
		var n: Node3D = p.node
		n.visible = visible and alive and (model == null or model.visible)
		if not n.visible:
			continue
		var bi := _bone(p.bone)
		if bi < 0:
			continue
		var bone_pos: Vector3 = (skeleton.global_transform * skeleton.get_bone_global_pose(bi)).origin
		var pb: Basis = p.basis
		if p.get("swing", false):
			pb = Basis(Vector3.RIGHT, _swing_angle()) * pb
		var po: Vector3 = p.offset
		po.x *= _slim
		n.global_transform = Transform3D(yaw * pb, bone_pos + yaw * (po * _model_scale / 0.6))
		n.scale = Vector3.ONE * (_model_scale / 0.6) * float(p.get("kscale", 1.0))
		if p.has("spin"):
			var rate := 6.0 if (has_goal or dash != null) else 1.2
			(p.spin as Node3D).rotate_object_local(Vector3.UP, delta * rate * float(get_meta("spin_boost", 1.0)))
		if p.has("flame"):
			var fl: GPUParticles3D = p.flame
			fl.amount_ratio = 1.0 if spec.get("flyer", false) or spec.get("hover", false) or has_goal or dash != null or global_position.y > 0.5 else 0.15
		if p.has("anim"):
			Kits.animate(p, delta, _part_t, _kick)
		if p.has("arcs"):
			var flick := int(_part_t * 14.0)
			for k in p.arcs.size():
				var arc: MeshInstance3D = p.arcs[k]
				var h := hash(flick * 7 + k)
				arc.visible = (h % 3) != 0
				var a := float(h % 628) / 100.0
				var tip := Vector3(0, 2.6, 0)
				var end := tip + Vector3(cos(a), -0.6 - float(h % 50) / 60.0, sin(a)) * 1.0
				arc.position = (tip + end) * 0.5
				arc.basis = Basis.looking_at((end - tip).normalized(), Vector3.UP if absf((end - tip).normalized().y) < 0.95 else Vector3.RIGHT)
				arc.scale = Vector3(1, 1, (end - tip).length())
	if delta > 0.0:
		_kick = 0.0


func tick(delta: float) -> void:
	if exhaust:
		exhaust.rotation.y = facing
		exhaust.visible = alive
		if exhaust_fx:
			exhaust_fx.speed_scale = 1.6 if (has_goal or dash != null) else 0.8
	for s in SLOTS:
		cds[s] = maxf(0.0, cds[s] - delta)
	for k in active_cd.keys():
		active_cd[k] = maxf(0.0, float(active_cd[k]) - delta)
	if not alive:
		respawn_t -= delta
		if respawn_t <= 0.0:
			game.respawn_hero(self)
		return
	energy = minf(max_energy, energy + energy_regen * delta)
	if repair_t > 0:
		repair_t -= delta
		hp = minf(max_hp, hp + 15.0 * delta)
	if game.in_fountain(self):
		hp = minf(max_hp, hp + max_hp * 0.12 * delta)
		energy = minf(max_energy, energy + max_energy * 0.12 * delta)
	if recall_t >= 0.0:
		recall_t += delta
		if recall_t >= D.RECALL_TIME:
			recall_t = -1.0
			game.finish_recall(self)
		return
	for s in recast.keys():
		recast[s].t -= delta
		if recast[s].t <= 0.0:
			end_recast(s)
	if launch_t > 0.0:
		launch_t -= delta
		var k := clampf(1.0 - launch_t / maxf(launch_dur, 0.01), 0.0, 1.0)
		global_position.y = sin(k * PI) * launch_h
		if launch_t <= 0.0:
			global_position.y = 0.0
			launch_t = 0.0
		return
	if dash != null:
		_tick_dash(delta)
		return
	if channel_t > 0.0:
		channel_t -= delta
		if is_stunned():
			channel_t = 0.0
		_play("Idle")
		return
	if bot != null and _bots_live():
		bot.tick(delta)
	super.tick(delta)


## Client puppet: timers that only matter for display, animation, and any dash being replayed.
func _bots_live() -> bool:
	if game == null:
		return true
	return game.launch_at <= 0.0 or game.time >= game.launch_at


func puppet_tick(delta: float) -> void:
	if exhaust:
		exhaust.rotation.y = facing
		exhaust.visible = alive
		if exhaust_fx:
			exhaust_fx.speed_scale = 1.6 if _net_speed > 0.8 else 0.8
	for s in SLOTS:
		cds[s] = maxf(0.0, cds[s] - delta)
	for k in active_cd.keys():
		active_cd[k] = maxf(0.0, float(active_cd[k]) - delta)
	if not alive:
		respawn_t = maxf(0.0, respawn_t - delta)
		return
	energy = minf(max_energy, energy + energy_regen * delta)
	if recall_t >= 0.0:
		recall_t += delta
	for sl in recast.keys():
		recast[sl].t -= delta
		if recast[sl].t <= 0.0:
			end_recast(sl)
	if dash != null:
		_tick_dash(delta)
		return
	if channel_t > 0.0:
		channel_t -= delta
		_play("Idle")
		return
	super.puppet_tick(delta)


func net_apply_detail(d: Dictionary) -> void:
	level = d.lv
	xp = d.xp
	gold = d.g
	skill_points = d.sp
	ranks = d.rk
	cds = d.cd
	active_cd = d.ac
	energy = d.en
	max_energy = d.me
	kills = d.k
	deaths = d.d
	assists = d.a
	cs = d.cs
	respawn_t = d.rs
	recall_t = d.rc
	repair_t = d.rp
	ad = d.ad
	ap = d.ap
	armor = d.ar
	attack_speed = d.as
	attack_range = d.rg
	move_speed = d.sp2
	hp_regen = d.rg2
	cdr = d.cdr
	lifesteal = d.ls
	energy_regen = d.er
	bonus = d.bn
	if d.has("tg"):
		shown_target = game.net_units.get(int(d.tg)) if int(d.tg) >= 0 else null
	var old_items := items.duplicate()
	items = d.it
	for id in items:
		if not id in old_items and D.ITEMS.has(id) and D.ITEMS[id].family != "consumable":
			mount_hardware(id)
	if items.size() < old_items.size():
		_sync_hardware()
	for k in buffs.keys():
		if not d.bf.has(k):
			buffs.erase(k)
	for k in d.bf:
		if buffs.has(k):
			buffs[k]["t"] = d.bf[k]
		else:
			buffs[k] = {"t": d.bf[k]}
	game.wards.charges_of(self).n = d.wn


func _tick_dash(delta: float) -> void:
	dash.t += delta
	var k := clampf(dash.t / dash.dur, 0.0, 1.0)
	var p: Vector3 = dash.from.lerp(dash.to, k)
	# Ground dashes stop at walls and structures (anything off the walkable navmesh).
	if float(dash.get("arc", 0.0)) <= 0.0:
		var map_rid: RID = game.get_world_3d().navigation_map
		var flat := Vector3(p.x, 0, p.z)
		var snap := NavigationServer3D.map_get_closest_point(map_rid, flat)
		if Vector2(snap.x - flat.x, snap.z - flat.z).length() > 0.35:
			k = 1.0
			p = Vector3(global_position.x, 0, global_position.z)
			dash.t = dash.dur
	p.y = sin(k * PI) * float(dash.get("arc", 0.0))
	global_position = p
	if model:
		model.rotation.y = facing
	if dash.has("on_step"):
		dash.on_step.call(self)
	if k >= 1.0:
		var d = dash
		dash = null
		global_position.y = 0
		if d.has("on_end"):
			d.on_end.call(self)


func start_dash(to: Vector3, dur: float, arc: float = 0.0, on_end = null, on_step = null, forced: bool = false) -> void:
	if root_t > 0.0 and not forced:
		return
	to = Abilities._stop_at_wall(game, global_position, to)
	to.y = 0
	var d := {"from": global_position, "to": to, "t": 0.0, "dur": dur, "arc": arc}
	if on_end != null:
		d["on_end"] = on_end
	if on_step != null:
		d["on_step"] = on_step
	var dir := to - global_position
	if dir.length() > 0.1:
		facing = atan2(dir.x, dir.z)
	dash = d
	target = null
	has_goal = false
	windup = -1.0
	_anim_state = ""
	_play("Jump" if arc > 0.0 else _run, 0.05, 1.6)


func start_recall() -> void:
	if not alive or recall_t >= 0.0:
		return
	if net_remote():
		game.net.send_cmd("recall", [])
		return
	if game.net.is_host():
		game.net.ev("recall", [net_id, true])
	stop()
	recall_t = 0.0
	_play("Idle")
	game.fx.recall_start(self)


func cancel_recall() -> void:
	if recall_t >= 0.0:
		recall_t = -1.0
		game.fx.recall_cancel(self)
		if game.net.is_host():
			game.net.ev("recall", [net_id, false])


## The second sword (the skirmish frame bolts one blade on each side). Hidden until dual_level.
var _offhand = null
var _offhand_out := false

func _hide_offhand() -> void:
	if int(spec.get("dual_level", 0)) <= 0:
		return
	for part in parts:
		if part.get("hw", "") == "" and (part.offset as Vector3).x < -0.5:
			_offhand = part
			(part.node as Node3D).visible = false
			return


func unlock_offhand() -> void:
	if _offhand_out or _offhand == null:
		return
	_offhand_out = true
	var n := _offhand.node as Node3D
	n.visible = true
	Hardware.assemble(n, 1.6, 0.5)
	if game and game.get("sfx"):
		game.sfx.at("blade", global_position, -2.0, 1.1)
	if is_player and game.get("hud"):
		game.hud.toast("Second sword drawn")


## Every swing also cuts the enemies in an arc in front of him. The arc widens with level, and
## once the second sword is out each swing lands a quick follow-up hit.
func _release_attack(t) -> void:
	super._release_attack(t)
	_kick = 1.0
	if buffs.has("empower") and t != null and is_instance_valid(t):
		var bonus_dmg: float = float(buffs.empower.get("bonus", 0.0))
		buffs.erase("empower")
		if t.alive:
			game.deal_damage(self, t, bonus_dmg, DmgType.PHYSICAL, true)
			game.fx.slash(t.global_position + Vector3(0, t.height * 0.5, 0), Color(1.0, 0.55, 0.15))
			if game.get("sfx"):
				game.sfx.at("chop", t.global_position, -3.0, 1.1)
	if not spec.get("cleave", false):
		return
	var arc := deg_to_rad(lerpf(100.0, 170.0, clampf((level - 1) / 17.0, 0.0, 1.0)))
	_cleave(t, 0.55, arc)
	if _offhand_out:
		var sweep := func():
			if alive:
				_cleave(null, 0.35, arc)
				if game.get("sfx"):
					game.sfx.at("blade", global_position, -6.0, 1.25)
		var tw := create_tween()
		tw.tween_interval(0.13)
		tw.tween_callback(sweep)


func _cleave(primary, fraction: float, arc: float) -> void:
	var fwd := Vector3(sin(facing), 0, cos(facing))
	for o in game.enemies_near(self, global_position, attack_range + 1.5):
		if o == primary or o.kind == Kind.STRUCTURE:
			continue
		var to: Vector3 = o.global_position - global_position
		to.y = 0
		if to.length() < 0.1 or fwd.angle_to(to.normalized()) > arc * 0.5:
			continue
		game.deal_damage(self, o, ad * fraction, DmgType.PHYSICAL, false)
		game.fx.slash(o.global_position + Vector3(0, o.height * 0.4, 0), D.TEAM_COLORS[team])


func order_move(p: Vector3) -> void:
	if net_remote():
		game.net.send_cmd("move", [p])
		return
	cancel_recall()
	super.order_move(p)


func order_attack(o) -> void:
	shown_target = o
	if net_remote():
		if o != null:
			game.net.send_cmd("attack", [o.net_id])
		return
	cancel_recall()
	if o != null and o == ignored:
		ignored = null   # clicking it deliberately lifts the "don't touch"
	super.order_attack(o)


static var _reflecting := false

func take_damage(amount: float, src) -> float:
	if recall_t >= 0.0 and amount > 0.0:
		cancel_recall()
	if buffs.has("voltaic") and amount > 0.0:
		var vb: Dictionary = buffs.voltaic
		amount *= 1.0 - float(vb.reduce)
		# Electrocute the attacker (once per 0.4 s each; never ping-pong between two barriers).
		if not _reflecting and src != null and is_instance_valid(src) and src != self and src.alive and src.team != team:
			var insulated: bool = src.get("buffs") != null and src.buffs.has("insulated")
			var last: float = vb.icd.get(src.get_instance_id(), -9.0)
			if not insulated and game.time - last > 0.4:
				vb.icd[src.get_instance_id()] = game.time
				_reflecting = true
				game.deal_damage(self, src, float(vb.zap), DmgType.MAGIC, true)
				_reflecting = false
				game.voltaic_zap(self, src)
	if buffs.has("charged") and amount > 0.0 and not _reflecting and src != null and is_instance_valid(src) and src != self and src.alive and src.team != team and src.kind != Kind.STRUCTURE:
		var ch: Dictionary = buffs.charged
		var last: float = ch.icd.get(src.get_instance_id(), -9.0)
		if game.time - last > 1.0:
			ch.icd[src.get_instance_id()] = game.time
			src.apply_stun(float(ch.stun))
			if game.get("fx"):
				game.fx.lightning(global_position + Vector3(0, 1.6, 0), src.global_position + Vector3(0, src.height * 0.6, 0), Color(0.5, 0.8, 1.0))
	if thorns > 0.0 and not _reflecting and src != null and is_instance_valid(src) and src != self and src.alive and src.team != team and src.kind != Kind.STRUCTURE:
		_reflecting = true
		game.deal_damage(self, src, amount * thorns, DmgType.TRUE, true)
		_reflecting = false
		if game.get("fx"):
			game.fx.slash(src.global_position + Vector3(0, src.height * 0.5, 0), Color(0.85, 0.85, 0.9))
	return super.take_damage(amount, src)


func die(killer) -> void:
	if not net_may_die() or not alive:
		return
	cancel_recall()
	dash = null
	channel_t = 0.0
	buffs.erase("empower")
	for fk in D.FLASKS:
		buffs.erase(fk)   # flasks last only while you stay alive
	for s in recast.keys():
		end_recast(s)
	_anim_state = ""
	_play("Death", 0.1)
	ring.visible = false
	respawn_t = D.RESPAWN_BASE + D.RESPAWN_PER_LEVEL * level
	if game.get("sfx"):
		game.sfx.at("explode", global_position, 0.0, 0.8)
		game.sfx.at("clang", global_position, -4.0, 0.6)
		game.sfx.at("steam", global_position, -6.0, 0.7)
	super.die(killer)


func revive(at: Vector3) -> void:
	alive = true
	global_position = at
	hp = max_hp
	energy = max_energy
	stop()
	slows.clear()
	stun_t = 0.0
	silence_t = 0.0
	ring.visible = true
	visible = true
	_anim_state = ""
	_play("Idle")
