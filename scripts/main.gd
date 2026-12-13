extends Node3D
## Ironfall match controller: builds the world, spawns everything, runs waves, resolves combat,
## rewards gold/xp, tracks vision, and routes player input.

const D = preload("res://scripts/data.gd")
const Env = preload("res://scripts/world_env.gd")
const MapScript = preload("res://scripts/map.gd")
const Unit = preload("res://scripts/unit.gd")
const HeroScript = preload("res://scripts/hero.gd")
const MinionScript = preload("res://scripts/minion.gd")
const StructureScript = preload("res://scripts/structure.gd")
const MonsterScript = preload("res://scripts/monster.gd")
const ProjectileScript = preload("res://scripts/projectile.gd")
const FxScript = preload("res://scripts/fx.gd")
const BotScript = preload("res://scripts/bot.gd")
const CameraScript = preload("res://scripts/camera_rig.gd")
const HudScript = preload("res://scripts/hud.gd")
const ControlsMenuScript = preload("res://scripts/controls_menu.gd")
const FogScript = preload("res://scripts/fog.gd")
const SfxScript = preload("res://scripts/sfx.gd")
const Abilities = preload("res://scripts/abilities.gd")

var map
var fx
var cam
var hud
var controls   # controls & settings overlay (scripts/controls_menu.gd)
var fog
var wards
var pickups
var sfx        # sound manager (scripts/sfx.gd)
var hazards    # Deadeye / Hound ability world logic (scripts/hazards.gd)
var sun: DirectionalLight3D

var units: Array = []
var heroes: Array = []
var structures: Array = []
var camps: Array = []          # [{type, pos, members: [], respawn_t}]
var projectiles: Array = []
var player = null
var time := 0.0
var started := false
var over := false
var winner := -1
var wave_n := 0
var next_wave := D.FIRST_WAVE
var team_kills := [0, 0]
var first_blood := false
var _vision_t := 0.0
var _spawn_queue: Array = []   # [{t, team, type, lane}]
var _grid := {}                # spatial hash: Vector2i -> [units]
const GRID := 12.0

# Input state
var aiming_slot := ""
var ward_aim := false          # placing a watch-lantern: next left click drops it
var attack_move := false
var autostart := ""            # hero id from cmdline for screenshots/tests


func _ready() -> void:
	randomize()
	sun = Env.build(self)
	map = MapScript.new()
	map.name = "Map"
	add_child(map)
	map.build(1337)
	fx = FxScript.new()
	fx.name = "Fx"
	fx.game = self
	add_child(fx)
	sfx = SfxScript.new()
	sfx.name = "Sfx"
	sfx.game = self
	add_child(sfx)
	sfx.start_music()
	hazards = preload("res://scripts/hazards.gd").new()
	hazards.name = "Hazards"
	hazards.game = self
	add_child(hazards)
	cam = CameraScript.new()
	cam.name = "CameraRig"
	cam.game = self
	add_child(cam)
	wards = preload("res://scripts/wards.gd").new()
	wards.name = "Wards"
	wards.setup(self)
	add_child(wards)
	pickups = preload("res://scripts/pickups.gd").new()
	pickups.name = "Pickups"
	pickups.setup(self)
	add_child(pickups)
	fog = FogScript.new()
	fog.name = "Fog"
	fog.game = self
	add_child(fog)
	hud = HudScript.new()
	hud.name = "Hud"
	hud.game = self
	add_child(hud)
	controls = ControlsMenuScript.new()
	controls.setup(self)
	hud.root.add_child(controls)
	controls.apply()
	_spawn_structures()
	_spawn_camps()
	cam.look_at_point(map.fountains[0])
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--hero="):
			autostart = a.trim_prefix("--hero=")
		elif a.begins_with("--timescale="):
			Engine.time_scale = float(a.trim_prefix("--timescale="))
		elif a.begins_with("--simtest="):
			_simtest = float(a.trim_prefix("--simtest="))
		elif a == "--botplayer":
			_botplayer = true
		elif a.begins_with("--shot="):
			_shot_path = a.trim_prefix("--shot=")
		elif a.begins_with("--out="):
			_shot_path = a.trim_prefix("--out=")
		elif a.begins_with("--shotat="):
			_shot_at = float(a.trim_prefix("--shotat="))
		elif a.begins_with("--camat="):
			var c := a.trim_prefix("--camat=").split(",")
			_cam_at = Vector3(float(c[0]), 0, float(c[1]))
		elif a.begins_with("--structhp="):
			_struct_hp = float(a.trim_prefix("--structhp="))
		elif a.begins_with("--buytest="):
			_buy_test = a.trim_prefix("--buytest=")
		elif a == "--scraptest":
			_scrap_test = 0.0
		elif a == "--rockettest":
			_rocket_test = 1
		elif a == "--wardtest":
			_ward_test = true
		elif a.begins_with("--zoom="):
			_zoom = float(a.trim_prefix("--zoom="))
		elif a.begins_with("--abshot="):
			_abshot = a.trim_prefix("--abshot=")
		elif a == "--rigshot":
			_rig_shot = true
		elif a == "--supertest":
			_force_super = true
		elif a == "--rigaim":
			_rig_aim = true
		elif a.begins_with("--rigyaw="):
			_rig_yaw = float(a.trim_prefix("--rigyaw="))
		elif a == "--projtest":
			_proj_test = true
		elif a == "--score":
			_score_shot = true
		elif a == "--shop":
			_shot_shop = true
	if autostart != "":
		start_match(autostart)
		if _botplayer:
			player.bot = BotScript.new()
			player.bot.setup(player, self)
	else:
		hud.show_hero_select()
		if _shot_path != "":
			await get_tree().create_timer(2.0).timeout
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(_shot_path)
			print("saved ", _shot_path)
			get_tree().quit()


var _shot_path := ""
var _shot_at := 5.0
var _shot_done := false
var _cam_at := Vector3.INF
var _shot_shop := false
var _zoom := 1.0
var _simtest := 0.0
var _botplayer := false
var _report_t := 0.0
var _inside_hits := 0
var _ward_test := false
var _rocket_test := 0
var _struct_hp := -1.0
var _buy_test := ""
var _scrap_test := -1.0   # debug: periodic scrap pops over nearby units (screenshots)
var _abshot := ""      # debug: stage one Deadeye/Hound ability for a screenshot
var _rig_shot := false
var _rig_aim := false
var _rig_yaw := 1.45
var _force_super := false   # debug: every lane counts as having its reactor down
var _super_shots := 0
var _super_splash_hits := 0
var _proj_test := false   # debug: line every projectile style up in front of the camera
var _score_shot := false
var _hold_score := false

## Debug staging for ability screenshots (--abshot=snipe|oil|anchor|barrier|hook).
func _stage_ability(scene: String) -> void:
	var p = player
	for s in ["Q", "W", "E", "R"]:
		p.ranks[s] = 1
	p.energy = 9999.0
	p.max_energy = 9999.0
	var e = null
	for h in heroes:
		if h.team != p.team:
			e = h
			break
	for h in heroes:
		if h != p and h != e:
			h.bot = null
			h.stop()
			h.global_position = Vector3(-200, 0, -200) if h.team == p.team else Vector3(200, 0, 200)
	for u in units:
		if u.kind == Unit.Kind.MINION:
			u.alive = false
			u.visible = false
	e.bot = null
	e.stop()
	var origin := Vector3(-30, 0, 30)
	var fwd := Vector3(-1, 0, 1).normalized()
	cam.locked = false
	cam.edge_pan = false
	cam.zoom = 0.75
	p.bot = null
	p.stop()
	match scene:
		"snipe":
			p.global_position = origin
			e.global_position = origin + fwd * 26.0
			p.cast("Q", e.global_position)
			p.target = e   # show the target marker
			cam.look_at_point(origin + fwd * 10.0)
		"oil":
			var spot := Vector3(-40, 0, 92)
			p.global_position = spot + Vector3(9, 0, -3)
			e.global_position = spot
			e.stop()
			e.apply_stun(8.0)
			e.move_speed = 0.0
			p.ranks["W"] = 2
			p.dash = null
			p.silence_t = 0.0
			p.channel_t = 0.0
			p.cast("W", spot)
			cam.look_at_point(spot)
		"anchor":
			p.global_position = origin
			e.global_position = Vector3(200, 0, 200)
			p.cast("E", origin + fwd * 9.0)
			cam.look_at_point(origin + fwd * 4.0)
		"barrier":
			p.global_position = origin
			e.global_position = origin + fwd * 4.0
			p.cast("R", p.global_position)
			cam.look_at_point(origin)
		"hook":
			p.global_position = origin
			e.global_position = origin + fwd * 14.0
			p.cast("Q", e.global_position)
			cam.look_at_point(origin + fwd * 7.0)


func _take_shot() -> void:
	Engine.time_scale = 1.0
	cam.edge_pan = false
	if _cam_at != Vector3.INF:
		cam.locked = false
		cam.look_at_point(_cam_at)
	if _shot_shop:
		player.global_position = player.spawn_point
		hud.toggle_shop()
	if not _hold_score:
		hud.show_scoreboard(false)
	cam.zoom = _zoom
	await get_tree().create_timer(0.6).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_shot_path)
	print("saved ", _shot_path)
	get_tree().quit()


func _sim_report() -> void:
	var alive_s := [0, 0]
	for s in structures:
		if s.alive:
			alive_s[s.team] += 1
	var minions := 0
	for u in units:
		if is_instance_valid(u) and u.kind == Unit.Kind.MINION:
			minions += 1
	var hs := []
	for h in heroes:
		var nw := int(h.gold)
		for it in h.items:
			nw += int(D.ITEMS[it].cost)
		hs.append("%s%s/%s L%d %d/%d/%d nw%d dmg%dk" % ["B" if h.team == 0 else "R", h.hero_id.left(3), h.role.left(3), h.level, h.kills, h.deaths, h.assists, nw, int(h.get_meta("hero_dmg", 0.0) / 1000.0)])
	print("   units-inside-structure samples: %d" % _inside_hits)
	print("   pickups taken: %s" % str(pickups.taken))
	print("   super drone rockets fired: %d" % _super_shots)
	print("[t=%ds fps=%d] kills %d-%d structs %d-%d minions %d proj %d | %s" % [int(time), Engine.get_frames_per_second(), team_kills[0], team_kills[1], alive_s[0], alive_s[1], minions, projectiles.size(), " | ".join(hs)])
	for h in heroes:
		if h.role == "jungle":
			var tgt: String = "-" if h.target == null or not is_instance_valid(h.target) else "%s@%s d=%.1f" % [h.target.display_name, str(h.target.global_position.round()), h.dist_to(h.target)]
			print("   JG %d pos=%s state=%s target=%s goal=%s path=%d/%d" % [h.team, str(h.global_position.round()), h.bot.state if h.bot else "", tgt, str(h.move_goal.round()) if h.has_goal else "-", h.path_i, h.path.size()])


# ---------------------------------------------------------------------------------------------
# Setup
# ---------------------------------------------------------------------------------------------

func start_match(hero_id: String) -> void:
	if started:
		return
	started = true
	var roles := D.BOT_ROLES.duplicate()
	# Each role has a pool of suitable platforms; bots pick from it, avoiding duplicates per team.
	var pools := {"top": ["vanguard", "ironclad", "dozer", "hound", "ronin", "lodestone", "bellows"], "jungle": ["razor", "hound", "ronin", "dozer"], "mid": ["tesla", "zephyr", "deadeye", "bellows"], "bot": ["longbow", "deadeye"], "support": ["vanguard", "zephyr", "ironclad", "salve", "lodestone"]}
	var player_role: String = {"vanguard": "top", "razor": "jungle", "longbow": "bot", "tesla": "mid", "ironclad": "top", "dozer": "top", "zephyr": "mid", "deadeye": "bot", "hound": "jungle", "ronin": "top", "salve": "support", "lodestone": "top", "bellows": "mid"}[hero_id]
	for t in [D.TEAM_BLUE, D.TEAM_RED]:
		var used_player := false
		var taken: Array = []
		if t == D.TEAM_BLUE:
			taken.append(hero_id)
		for i in roles.size():
			var role: String = roles[i]
			if role == "bot" and i == 4:
				role = "support"
			var pool: Array = pools[role].filter(func(x): return not x in taken)
			if pool.is_empty():
				pool = pools[role]
			var id: String = pool[randi() % pool.size()]
			var is_p: bool = t == D.TEAM_BLUE and not used_player and role == player_role
			if is_p:
				id = hero_id
				used_player = true
			taken.append(id)
			var h = _spawn_hero(id, t, role, is_p)
			if is_p:
				player = h
	cam.follow = player
	cam.locked = bool(controls.settings.cam_lock)
	hud.on_match_started()
	controls.apply()
	fog.enable(player.team)


func _spawn_hero(id: String, t: int, role: String, is_player: bool):
	var h = HeroScript.new()
	h.is_player = is_player
	h.role = role
	h.setup_hero(id, t, self)
	var f: Vector3 = map.fountains[t]
	var off := Vector3(randf_range(-4, 4), 0, randf_range(-4, 4))
	h.spawn_point = f + off
	add_child(h)
	h.global_position = h.spawn_point
	if not is_player:
		h.bot = BotScript.new()
		h.bot.setup(h, self)
	heroes.append(h)
	units.append(h)
	return h


func _spawn_structures() -> void:
	for s in map.structure_spots:
		var st = StructureScript.new()
		st.setup_structure(s.team, s.kind, s.lane, self)
		add_child(st)
		st.global_position = s.pos
		structures.append(st)
		units.append(st)
	update_structure_vulnerability()


func _spawn_camps() -> void:
	for c in map.camp_spots:
		var rec := {"type": c.type, "pos": c.pos, "members": [], "respawn_t": -1.0}
		camps.append(rec)
		_fill_camp(rec)


func _fill_camp(rec: Dictionary) -> void:
	rec.members.clear()
	var n: int = D.CAMPS[rec.type].count
	for i in n:
		var m = MonsterScript.new()
		var off := Vector3.ZERO if n == 1 else Vector3(cos(i * TAU / n), 0, sin(i * TAU / n)) * 2.5
		m.setup_monster(rec.type, rec.pos + off, rec, self)
		add_child(m)
		m.global_position = rec.pos + off
		rec.members.append(m)
		units.append(m)
	rec.respawn_t = -1.0


# ---------------------------------------------------------------------------------------------
# Main loop
# ---------------------------------------------------------------------------------------------

func _process(delta: float) -> void:
	if not started or over:
		_rebuild_grid()
		for s in structures:
			s.tick(0.0)
		return
	time += delta
	if _scrap_test >= 0.0 and player != null and time >= _shot_at - 0.05:
		# Debug: one scrap pop over the player and the nearest few units, just before the
		# screenshot fires (it waits 0.6 s), so the shot catches them mid-animation.
		_scrap_test = -1.0
		var near := [player]
		for u in units:
			if is_instance_valid(u) and u.alive and u != player and u.global_position.distance_to(player.global_position) < 16.0 and near.size() < 5:
				near.append(u)
		var amounts := [21, 14, 60, 300, 22]
		for k in near.size():
			fx.scrap_pop(_scrap_at(near[k]), amounts[k % amounts.size()], amounts[k % amounts.size()] >= 300)
	if _buy_test != "" and player != null and time > 1.0:
		# Debug: buy an item (and its lower tiers) to preview the purchase popup.
		var chain: Array = []
		var cur := _buy_test
		while cur != "":
			chain.push_front(cur)
			cur = D.ITEMS[cur].get("from", "")
		_buy_test = ""
		for id in chain:
			player.gold += D.ITEMS[id].cost
			player.buy(id)
		hud.upgrade_popup.show_item(player, chain[-1])
	if "--structreset" in OS.get_cmdline_user_args() and _struct_hp < 0.0 and time > 3.0 and not has_meta("sr"):
		# Debug: repair every structure (as a reactor respawn does) to exercise damage.reset().
		set_meta("sr", true)
		for st in structures:
			st.hp = st.max_hp
			st.damage.reset()
		print("structreset done")
	if _struct_hp >= 0.0 and time > 0.3:
		# Debug: damage every structure down to the given fraction to preview damage states.
		var frac := _struct_hp
		_struct_hp = -1.0
		for st in structures:
			st.hp = st.max_hp * frac
			st.damage.update()
	if _rocket_test > 0 and player != null:
		# Debug: park an enemy mech inside the blue mid outer tower's range and have the player
		# fire Rocket Lance at it, so a screenshot catches rockets in flight.
		for h in heroes:
			if h.team != player.team:
				h.global_position = Vector3(-14, 0, 14)
				h.stop()
				h.hp = h.max_hp
				break
		if _rocket_test == 1 and time > 0.8:
			_rocket_test = 2
			player.global_position = Vector3(-30, 0, 30)
			player.skill_points += 1
			player.rank_up("Q")
		if _rocket_test == 2 and time > 1.0:
			_rocket_test = 3
			player.cast("Q", Vector3(-14, 0, 14))
	if player != null and OS.get_cmdline_user_args().size() > 0:
		var ua := OS.get_cmdline_user_args()
		if "--mmhover" in ua:
			hud._mm_hover = true
		if "--shop" in ua and not has_meta("shop_opened"):
			set_meta("shop_opened", true)
			player.gold += 3000
			for a in ua:
				if a.begins_with("--shopcat="):
					hud.shop.category = a.trim_prefix("--shopcat=")
		if "--wardaim" in ua and time > 1.0 and time < 1.2:
			ward_aim = true
		if "--controls" in ua and time > 1.0 and not has_meta("ctl_shot"):
			set_meta("ctl_shot", true)
			controls.open()
	if _ward_test and player != null and time > 0.5:
		_ward_test = false
		player.global_position = _cam_at + Vector3(-4, 0, 3)
		wards.place(player, _cam_at)
	if _abshot != "" and not has_meta("abshot") and time > 0.6:
		set_meta("abshot", true)
		_stage_ability(_abshot)
		_shot_at = time + 0.35 if _abshot == "snipe" else (time + 0.14 if _abshot == "hook" else (time + 1.8 if _abshot == "oil" else time + 1.0))
	if _rig_shot and player != null and not has_meta("rigshot") and time > 0.4:
		set_meta("rigshot", true)
		var spot := Vector3(0, 0, 18)
		for h in heroes:
			if h == player:
				continue
			h.bot = null
			h.stop()
			h.global_position = Vector3(220, 0, 220)
		for u in units:
			if u.kind == Unit.Kind.MINION:
				u.alive = false
				u.visible = false
		player.bot = null
		player.stop()
		player.channel_t = 0.0
		if _force_super:
			# Display lineup: a super drone beside a melee and a ranged drone, frozen in place.
			var lineup := [["super", 7.0], ["melee", 14.0], ["ranged", 17.5], ["siege", 21.0]]
			for ent in lineup:
				_spawn_minion(0, ent[0], "mid")
				var mm = units[units.size() - 1]
				mm.global_position = spot + Vector3(ent[1], 0, 1)
				mm.move_speed = 0.0
				mm.attack_range = 0.0
		player.dash = null
		player.hp = player.max_hp
		player.global_position = spot
		player.facing = _rig_yaw
		if player.model:
			player.model.rotation.y = _rig_yaw
		if player.rig and _rig_aim:
			player.rig.aim = 1.0
			player.rig.shoulder(8.0)
		cam.locked = false
		cam.edge_pan = false
		cam.look_at_point(spot)
		_shot_at = time + 0.8
	if _rig_shot and player != null and has_meta("rigshot"):
		# Hold the staged pose: nothing may turn or move him before the screenshot.
		player.stop()
		player.target = null
		player.facing = _rig_yaw
		if player.model:
			player.model.rotation.y = _rig_yaw
	if _score_shot and player != null and time >= _shot_at - 0.05:
		_score_shot = false
		_hold_score = true
		player.items = ["plate1", "melee2d"]
		player.recompute()
		var n := 0
		for h in heroes:
			if h.team != player.team and n < 2:
				h.items = ["energy2c"]
				h.recompute()
				n += 1
		hud.show_scoreboard(true)
	if _proj_test and player != null and time >= _shot_at - 0.05:
		# Debug: one of every projectile style, flying slowly across the camera, caught mid-flight.
		_proj_test = false
		var styles: Array = ProjectileScript.STYLES
		var fwd := Vector3(0, 0, 1)
		var side := Vector3(fwd.z, 0, -fwd.x)
		var col: Color = D.TEAM_COLORS[player.team].lightened(0.2)
		var i := 0
		for st in styles:
			var pr = ProjectileScript.new()
			pr.setup(self, player, col, false)
			pr.homing = false
			pr.visual_only = true
			pr.rocket = false
			pr.speed = 2.0
			pr.dir = fwd
			pr.range_left = 30.0
			pr.dmg = 0.0
			add_child(pr)
			pr.global_position = player.global_position + fwd * -6.0 + side * (float(i) - 5.0) * 2.2 + Vector3(0, 5.0, 0)
			if st == "rocket":
				pr.make_rocket(fwd, 1.2)
			else:
				pr.apply_style(st)
			pr.look_at(pr.global_position + fwd, Vector3.UP)
			projectiles.append(pr)
			i += 1
	if _shot_path != "" and not _shot_done and time >= _shot_at:
		_shot_done = true
		_take_shot()
	if _simtest > 0.0:
		for u in units:
			if is_instance_valid(u) and u.alive and (u.kind == Unit.Kind.HERO or u.kind == Unit.Kind.MINION) and (u.kind != Unit.Kind.HERO or u.dash == null):
				for st in structures:
					var half: float = map.FOOTPRINTS[st.skind] * 0.5
					var d: Vector2 = (u.flat_pos() - st.flat_pos()).abs()
					if d.x < half - 0.3 and d.y < half - 0.3:
						_inside_hits += 1
						if _inside_hits < 6 or _inside_hits % 200000 == 0:
							var nav_rid: RID = get_world_3d().navigation_map
							var cp := NavigationServer3D.map_get_closest_point(nav_rid, Vector3(st.global_position.x, 0, st.global_position.z))
							print("INSIDE %s team%d at %s in %s(%s) %s; nav closest to struct centre=%s" % [u.display_name, u.team, str(u.global_position.round()), st.skind, str(st.alive), str(st.global_position.round()), str(cp.round())])
		_report_t -= delta
		if _report_t <= 0.0:
			_report_t = 180.0
			_sim_report()
		if time >= _simtest:
			_sim_report()
			get_tree().quit()
	_rebuild_grid()
	_waves(delta)
	_camp_respawns(delta)
	for h in heroes:
		h.gold += D.PASSIVE_GOLD_PER_SEC * delta if time > 20.0 else 0.0
	var snapshot := units.duplicate()
	for u in snapshot:
		if is_instance_valid(u):
			u.tick(delta)
	for i in range(projectiles.size() - 1, -1, -1):
		var p = projectiles[i]
		if not p.tick(delta):
			p.queue_free()
			projectiles.remove_at(i)
	_vision_t -= delta
	if _vision_t <= 0.0:
		_vision_t = 0.12
		_update_vision()
	wards.tick(delta)
	pickups.tick(delta)
	_player_hover()


func _rebuild_grid() -> void:
	_grid.clear()
	for u in units:
		if not is_instance_valid(u) or not u.alive:
			continue
		var k := Vector2i(int(floor(u.global_position.x / GRID)), int(floor(u.global_position.z / GRID)))
		if not _grid.has(k):
			_grid[k] = []
		_grid[k].append(u)


func nearby_units(pos: Vector3, r: float) -> Array:
	var out: Array = []
	var c0 := Vector2i(int(floor((pos.x - r) / GRID)), int(floor((pos.z - r) / GRID)))
	var c1 := Vector2i(int(floor((pos.x + r) / GRID)), int(floor((pos.z + r) / GRID)))
	var r2 := (r + 4.0) * (r + 4.0)
	for gx in range(c0.x, c1.x + 1):
		for gz in range(c0.y, c1.y + 1):
			var cell = _grid.get(Vector2i(gx, gz))
			if cell == null:
				continue
			for u in cell:
				if is_instance_valid(u) and u.alive:
					var dx: float = u.global_position.x - pos.x
					var dz: float = u.global_position.z - pos.z
					if dx * dx + dz * dz <= r2:
						out.append(u)
	return out


func enemies_near(src, pos: Vector3, r: float) -> Array:
	var out: Array = []
	for o in nearby_units(pos, r):
		if src.is_enemy(o) and o.targetable() and o.visible_to[src.team]:
			if Vector2(o.global_position.x - pos.x, o.global_position.z - pos.z).length() <= r + o.radius:
				out.append(o)
	return out


func best_target_near(hero, point: Vector3, rng: float, heroes_first: bool):
	var best = null
	var best_s := INF
	for o in nearby_units(hero.global_position, rng + 4.0):
		if not hero.can_target(o) or hero.dist_to(o) > rng + o.radius:
			continue
		var s: float = Vector2(o.global_position.x - point.x, o.global_position.z - point.z).length()
		if heroes_first and o.kind != Unit.Kind.HERO:
			s += 100.0
		if o.kind == Unit.Kind.STRUCTURE:
			s += 200.0
		if s < best_s:
			best_s = s
			best = o
	return best


func best_ally_near(hero, point: Vector3, rng: float):
	var best = null
	var best_s := INF
	for o in nearby_units(hero.global_position, rng + 4.0):
		if o.team != hero.team or not o.alive or not o.targetable() or o.kind == Unit.Kind.STRUCTURE:
			continue
		if hero.dist_to(o) > rng + o.radius:
			continue
		var s: float = Vector2(o.global_position.x - point.x, o.global_position.z - point.z).length()
		# Prefer the most wounded ally under the cursor.
		s += (o.hp / maxf(o.max_hp, 1.0)) * 4.0
		if s < best_s:
			best_s = s
			best = o
	return best


func heal(src, dst, amount: float) -> void:
	if dst == null or not is_instance_valid(dst) or not dst.alive or amount <= 0.0:
		return
	if src != null and is_instance_valid(src) and dst.team != src.team:
		return
	var power := 1.0
	if src != null and is_instance_valid(src) and src.get("bonus") != null:
		power += float(src.bonus.get("heal", 0.0))
	var got: float = amount * power
	dst.hp = minf(dst.max_hp, dst.hp + got)
	fx.float_text(dst.global_position + Vector3(0, dst.height + 0.8, 0), "+%d" % int(round(got)), Color(0.45, 1.0, 0.55), 60)
	if get("sfx"):
		sfx.at("field", dst.global_position, -8.0, 1.4)
	if dst.get("model") != null:
		fx.blink(dst.global_position + Vector3(0, dst.height * 0.5, 0), Color(0.5, 1.0, 0.6))


## A cloud of restorative vapour: heals allies standing in it.
func mend_field(hero, pos: Vector3, radius: float, dur: float, heal_per_tick: float) -> void:
	var col := Color(0.45, 0.9, 0.55)
	fx.telegraph(pos, radius, dur, col)
	fx.shockwave(pos, radius, col)
	var ticks := int(dur / 0.5)
	for i in ticks:
		var pulse := func():
			if not is_instance_valid(hero):
				return
			for o in nearby_units(pos, radius + 2.0):
				if o.team == hero.team and o.alive and o.targetable() and o.kind != Unit.Kind.STRUCTURE:
					if Vector2(o.global_position.x - pos.x, o.global_position.z - pos.z).length() <= radius + o.radius:
						heal(hero, o, heal_per_tick)
		get_tree().create_timer(0.5 * (i + 1)).timeout.connect(pulse)


func in_fountain(h) -> bool:
	return h.flat_pos().distance_to(Vector2(map.fountains[h.team].x, map.fountains[h.team].z)) < 14.0


# ---------------------------------------------------------------------------------------------
# Waves / camps
# ---------------------------------------------------------------------------------------------

func _waves(delta: float) -> void:
	if time >= next_wave:
		wave_n += 1
		next_wave += D.WAVE_INTERVAL
		for t in [D.TEAM_BLUE, D.TEAM_RED]:
			for lane in ["top", "mid", "bot"]:
				var types := ["melee", "melee", "melee"]
				if _enemy_inhib_dead(t, lane):
					types.push_front("super")
				if wave_n % 3 == 0:
					types.append("siege")
				types += ["ranged", "ranged", "ranged"]
				for i in types.size():
					_spawn_queue.append({"t": time + i * 0.9, "team": t, "type": types[i], "lane": lane})
		if wave_n == 1:
			hud.announce("Drone waves deployed")
	for i in range(_spawn_queue.size() - 1, -1, -1):
		var q = _spawn_queue[i]
		if time >= q.t:
			_spawn_queue.remove_at(i)
			_spawn_minion(q.team, q.type, q.lane)


func _enemy_inhib_dead(t: int, lane: String) -> bool:
	if _force_super:
		return true
	for s in structures:
		if s.team != t and s.skind == "inhib" and s.lane == lane:
			return not s.alive
	return false


func _spawn_minion(t: int, type: String, lane: String) -> void:
	var pts: Array = map.lane_path(lane, t)
	var m = MinionScript.new()
	var scale := 1.0 + time / 60.0 * 0.035
	m.setup_minion(t, type, lane, pts, self, scale)
	add_child(m)
	var start: Vector3 = pts[0]
	var dir: Vector3 = (pts[1] - pts[0]).normalized()
	var side := Vector3(-dir.z, 0, dir.x)
	var nav_rid: RID = get_world_3d().navigation_map
	var sp := NavigationServer3D.map_get_closest_point(nav_rid, start + side * randf_range(-2.5, 2.5))
	m.global_position = Vector3(sp.x, 0, sp.z)
	units.append(m)


func _camp_respawns(delta: float) -> void:
	for rec in camps:
		if rec.respawn_t >= 0.0:
			rec.respawn_t -= delta
			if rec.respawn_t <= 0.0:
				for m in rec.members:
					if is_instance_valid(m):
						units.erase(m)
						m.queue_free()
				_fill_camp(rec)
				if rec.type == "boss":
					hud.announce("The Colossus has re-activated")


# ---------------------------------------------------------------------------------------------
# Combat
# ---------------------------------------------------------------------------------------------

func deal_damage(src, dst, amount: float, dtype: int, is_ability: bool) -> void:
	if dst == null or not is_instance_valid(dst) or not dst.alive:
		return
	var dmg := amount
	if src != null and is_instance_valid(src) and src.kind == Unit.Kind.HERO and src.buffs.has("colossus"):
		dmg *= 1.2
	# Junglers carry a salvage rig: bonus damage to monsters and reduced damage taken from them.
	if dst.kind == Unit.Kind.CAMP and src != null and is_instance_valid(src) and src.kind == Unit.Kind.HERO and src.role == "jungle":
		dmg *= 1.6
	if src != null and is_instance_valid(src) and src.kind == Unit.Kind.CAMP and dst.kind == Unit.Kind.HERO and dst.role == "jungle":
		dmg *= 0.6
	match dtype:
		Unit.DmgType.PHYSICAL:
			dmg *= 100.0 / (100.0 + maxf(0.0, dst.armor))
		Unit.DmgType.MAGIC:
			dmg *= 100.0 / (100.0 + maxf(0.0, dst.armor * 0.5))
	if src != null and is_instance_valid(src) and src.kind == Unit.Kind.HERO and dst.kind == Unit.Kind.HERO:
		src.set_meta("hit_ally_hero_t", time)
		src.set_meta("hit_ally_hero_team", dst.team)
	var dealt: float = dst.take_damage(dmg, src)
	if src != null and is_instance_valid(src) and src.kind == Unit.Kind.HERO and dst.kind == Unit.Kind.HERO:
		src.set_meta("hero_dmg", src.get_meta("hero_dmg", 0.0) + dealt)
	if src != null and is_instance_valid(src) and not is_ability and src.lifesteal > 0.0 and src.alive:
		src.hp = minf(src.max_hp, src.hp + dealt * src.lifesteal)
	if player != null and (src == player or dst == player):
		var col := Color(1, 1, 1) if src == player else Color(1, 0.35, 0.3)
		if is_ability and src == player:
			col = Color(0.6, 0.85, 1.0)
		if dtype == Unit.DmgType.TRUE:
			col = Color(1, 0.95, 0.7)
		fx.float_text(dst.global_position + Vector3(0, dst.height + 0.6, 0), str(int(round(dmg))), col, 72 if src == player and dst.kind == Unit.Kind.HERO else 56)


func spawn_attack_projectile(src, t) -> void:
	var p = ProjectileScript.new()
	var col: Color = D.TEAM_COLORS[src.team] if src.team < 2 else Color(1.0, 0.7, 0.3)
	p.setup(self, src, col.lightened(0.2), false)
	p.target = t
	p.dmg = src.ad
	p.dtype = Unit.DmgType.PHYSICAL
	p.speed = src.projectile_speed
	p.homing = true
	add_child(p)
	p.global_position = src.global_position + Vector3(0, src.height * 0.6, 0) + Vector3(sin(src.facing), 0, cos(src.facing)) * src.radius
	projectiles.append(p)
	if src.kind == Unit.Kind.HERO and src.spec.frame == "artillery":
		# Longbow's autoloader fires mini rockets from the shoulder mortar.
		p.global_position = src.global_position + Vector3(0, src.height * 0.95, 0)
		p.speed = src.projectile_speed * 0.85
		var fwd := Vector3(sin(src.facing), 0, cos(src.facing))
		p.make_rocket(fwd + Vector3(0, 0.9, 0), 1.1)
		p.splash = 2.0
	elif src.kind == Unit.Kind.MINION and src.get("mtype") == "super":
		# Super drone: a small steam rocket from its weapon pod that bursts for splash damage.
		var sfwd := Vector3(sin(src.facing), 0, cos(src.facing))
		p.global_position = src.global_position + Vector3(0, src.height * 1.15, 0) + sfwd * (src.radius + 0.6)
		p.speed = src.projectile_speed
		p.make_rocket(sfwd + Vector3(0, 0.7, 0), 0.9)
		p.splash = maxf(src.splash_radius, 3.0)
		p.splash_frac = 0.6
		_super_shots += 1
	elif src.kind == Unit.Kind.HERO and src.rig:
		# Deadeye: a fast rifle tracer from the muzzle.
		p.global_position = src.rig.muzzle_pos()
		p.speed = 110.0
		src.rig.kick()
		p.apply_style("tracer")
	else:
		p.apply_style(ProjectileScript.style_for(src))
	if src.kind == Unit.Kind.HERO:
		fx.muzzle(p.global_position, col)
	_attack_sound(src, p.global_position)


## Basic-attack report for ranged units.
func _attack_sound(src, pos: Vector3) -> void:
	if src.kind == Unit.Kind.HERO:
		match src.hero_id:
			"longbow": sfx.at("rocket", pos, -9.0, 1.35)
			"tesla": sfx.at("zap", pos, -5.0)
			"ironclad": sfx.at("cannon", pos, -5.0, 1.1)
			"zephyr": sfx.at("harpoon", pos, -6.0, 1.15)
			"deadeye":
				sfx.at("rifle", pos, -2.0, 0.75)
				sfx.at("cannon", pos, -12.0, 1.6)
			_: sfx.at("rifle", pos, -6.0)
	elif src.kind == Unit.Kind.MINION and src.get("mtype") == "siege":
		sfx.at("cannon", pos, -9.0, 0.9)
	elif src.kind == Unit.Kind.MINION and src.get("mtype") == "super":
		sfx.at("rocket", pos, -8.0, 1.3)
	else:
		sfx.at("rifle", pos, -14.0, 1.1)


## Turret shot: a steam rocket out of the cannon that arcs in and bursts on the target.
func spawn_tower_rocket(src, t, dmg: float, from: Vector3, launch_dir: Vector3) -> void:
	var p = ProjectileScript.new()
	var col: Color = D.TEAM_COLORS[src.team]
	p.setup(self, src, col, false)
	p.target = t
	p.dmg = dmg
	p.dtype = Unit.DmgType.PHYSICAL
	p.speed = 34.0
	p.homing = true
	add_child(p)
	p.global_position = from
	p.make_rocket(launch_dir + Vector3(0, 0.6, 0), 1.9)
	projectiles.append(p)


func spawn_skillshot(hero, dir: Vector3, rng: float, width: float, speed: float, dmg: float, pierce: bool, explode: float, dtype: int, rocket: bool = false):
	var p = ProjectileScript.new()
	var col: Color = D.TEAM_COLORS[hero.team].lightened(0.25)
	p.setup(self, hero, col, true)
	p.homing = false
	p.dir = dir
	p.range_left = rng
	p.width = width
	p.speed = speed
	p.dmg = dmg
	p.dtype = dtype
	p.pierce = pierce
	p.explode = explode
	p.is_ability = true
	add_child(p)
	p.global_position = hero.global_position + Vector3(0, 1.8, 0) + dir * 1.2
	p.look_at(p.global_position + dir, Vector3.UP)
	if rocket:
		p.make_rocket(dir, 2.0)
	else:
		p.apply_style(ProjectileScript.skill_style_for(hero))
	projectiles.append(p)
	fx.muzzle(p.global_position, col)
	hero.facing = atan2(dir.x, dir.z)
	if hero.model:
		hero.model.rotation.y = hero.facing
	return p


func artillery_barrage(hero, pos: Vector3, radius: float, shells: int, dmg: float, delay: float) -> void:
	var col: Color = D.TEAM_COLORS[hero.team]
	fx.telegraph(pos, radius, delay + shells * 0.22, col)
	for i in shells:
		var t := delay + i * 0.22
		var off := Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)).normalized() * randf() * radius * 0.8
		var at := pos + off
		var launch := func():
			var rk = ProjectileScript.new()
			rk.setup(self, hero, col, false)
			rk.homing = false
			rk.speed = 55.0
			var start: Vector3 = at + Vector3(randf_range(-6, 6), 30.0, randf_range(-6, 6))
			rk.dir = (at - start).normalized()
			rk.range_left = start.distance_to(at)
			rk.width = 0.0
			rk.dmg = 0.0
			rk.visual_only = true
			add_child(rk)
			rk.global_position = start
			rk.make_rocket(rk.dir, 1.8)
			projectiles.append(rk)
			sfx.at("rocket", at, -10.0, 0.8)
		var fly_time := 31.0 / 55.0
		get_tree().create_timer(maxf(0.01, t - fly_time)).timeout.connect(launch)
		var boom := func():
			fx.explosion(at + Vector3(0, 0.5, 0), 2.2, Color(1, 0.6, 0.3))
			shake(0.15)
			if not is_instance_valid(hero):
				return
			for o in nearby_units(at, 3.5 + 2.0):
				if o.team != hero.team and o.alive and o.targetable() and Vector2(o.global_position.x - at.x, o.global_position.z - at.z).length() <= 3.5 + o.radius:
					deal_damage(hero, o, dmg, Unit.DmgType.PHYSICAL, true)
		get_tree().create_timer(t).timeout.connect(boom)


func emp_field(hero, pos: Vector3, radius: float, dur: float, dmg_per_sec: float, slow: float) -> void:
	var col: Color = D.TEAM_COLORS[hero.team].lightened(0.2)
	fx.telegraph(pos, radius, dur, col)
	fx.shockwave(pos, radius, col)
	var ticks := int(dur / 0.5)
	for i in ticks:
		var pulse := func():
			if not is_instance_valid(hero):
				return
			for o in nearby_units(pos, radius + 2.0):
				if o.team != hero.team and o.alive and o.targetable() and Vector2(o.global_position.x - pos.x, o.global_position.z - pos.z).length() <= radius + o.radius:
					deal_damage(hero, o, dmg_per_sec * 0.5, Unit.DmgType.MAGIC, true)
					o.apply_slow(slow, 0.6)
					fx.melee_hit(o.global_position + Vector3(0, 1, 0), col)
		get_tree().create_timer(0.5 * (i + 1)).timeout.connect(pulse)


func chain_lightning(hero, first, dmg: float, bounces: int, brange: float) -> void:
	var col: Color = D.TEAM_COLORS[hero.team].lightened(0.4)
	var hit := {}
	var cur = first
	var from: Vector3 = hero.global_position + Vector3(0, 2.5, 0)
	for i in bounces:
		if cur == null:
			break
		hit[cur] = true
		var to: Vector3 = cur.global_position + Vector3(0, cur.height * 0.6, 0)
		fx.beam_line(from, to, col, 0.35, 0.35)
		deal_damage(hero, cur, dmg * pow(0.85, i), Unit.DmgType.MAGIC, true)
		from = to
		var nxt = null
		var nd := INF
		for o in nearby_units(cur.global_position, brange):
			if hit.has(o) or not hero.can_target(o):
				continue
			var d: float = o.dist_to(cur)
			if d < brange and d < nd:
				nd = d
				nxt = o
		cur = nxt


var _shake := 0.0
func shake(amount: float) -> void:
	cam.add_shake(amount)


# ---------------------------------------------------------------------------------------------
# Deaths, rewards, structures
# ---------------------------------------------------------------------------------------------

func _credited_hero(u, killer):
	if killer != null and is_instance_valid(killer) and killer.kind == Unit.Kind.HERO:
		return killer
	# Heroes executed by turrets/minions: last enemy hero to hit within 10s gets it.
	var best = null
	var bt := -INF
	for h in u.recent_hero_hits:
		if is_instance_valid(h) and h.team != u.team and time - u.recent_hero_hits[h] < 10.0 and u.recent_hero_hits[h] > bt:
			bt = u.recent_hero_hits[h]
			best = h
	return best


## Where a Scrap pop appears: just above the unit's head.
func _scrap_at(u) -> Vector3:
	return u.global_position + Vector3(0, float(u.height) + 0.9, 0)


func on_unit_died(u, killer) -> void:
	var credit = _credited_hero(u, killer)
	match u.kind:
		Unit.Kind.MINION:
			units.erase(u)
			if credit != null and killer == credit:
				credit.gold += u.gold_value
				credit.cs += 1
				if credit == player:
					fx.scrap_pop(_scrap_at(u), u.gold_value)
					sfx.ui("coins", -15.0, 1.2)
			_share_xp(u, 1 - u.team if u.team < 2 else -1)
		Unit.Kind.CAMP:
			if credit != null:
				var avg := 0.0
				for h in heroes:
					avg += h.level
				avg /= maxf(1.0, heroes.size())
				var ahead := maxf(0.0, credit.level - avg)
				var cg := int(u.gold_value * maxf(D.CAMP_GOLD_FLOOR, 1.0 - D.CAMP_GOLD_PENALTY * ahead))
				var cx := int(u.xp_value * maxf(D.CAMP_XP_FLOOR, 1.0 - D.CAMP_XP_PENALTY * ahead))
				if u.ctype == "boss":
					cg = u.gold_value
					cx = u.xp_value
				credit.gold += cg
				credit.gain_xp(cx)
				if credit == player:
					fx.scrap_pop(_scrap_at(u), cg, u.ctype == "boss")
					sfx.ui("coins", -12.0, 1.1)
			var rec = u.camp
			var all_dead := true
			for m in rec.members:
				if is_instance_valid(m) and m.alive:
					all_dead = false
			if all_dead:
				rec.respawn_t = D.CAMPS[rec.type].respawn
				if credit != null:
					if D.CAMPS[rec.type].get("buff", false):
						credit.buffs["power_cell"] = {"t": 90.0}
						credit.recompute()
						if credit.team == player.team:
							hud.announce("%s claimed a Power Cell" % credit.display_name)
					if D.CAMPS[rec.type].get("boss", false):
						for h in heroes:
							if h.team == credit.team and h.alive:
								h.buffs["colossus"] = {"t": 150.0}
								h.gold += 250
						hud.announce(("Your" if credit.team == player.team else "Enemy") + " team destroyed the Colossus!")
		Unit.Kind.HERO:
			u.deaths += 1
			var killer_team: int = 1 - u.team
			team_kills[killer_team] += 1
			var assisters: Array = []
			for h in u.recent_hero_hits:
				if is_instance_valid(h) and h != credit and h.team != u.team and time - u.recent_hero_hits[h] < 10.0:
					assisters.append(h)
			var bounty := 300
			if not first_blood:
				bounty += 100
				first_blood = true
				hud.announce("FIRST BLOOD")
			if credit != null:
				credit.kills += 1
				credit.gold += bounty
				credit.gain_xp(int(u.level * 40 + 60))
				if credit == player:
					fx.scrap_pop(_scrap_at(u), bounty, true)
			for a in assisters:
				a.assists += 1
				a.gold += int(150.0 / maxf(1, assisters.size()))
				a.gain_xp(int(u.level * 25 + 30))
			hud.kill_feed(credit, u, assisters.size())
			if u == player:
				hud.announce("You have been destroyed")
			elif credit == player:
				hud.announce("You destroyed %s" % u.display_name)
			u.recent_hero_hits.clear()
		Unit.Kind.STRUCTURE:
			if credit != null:
				credit.gold += u.gold_value
				if credit == player:
					fx.scrap_pop(_scrap_at(u), u.gold_value, true)
					sfx.ui("coins", -8.0, 0.9)
			for h in heroes:
				if h.team != u.team:
					h.gold += D.STRUCTURES[u.skind].team_gold
			if u.skind == "nexus":
				_game_over(1 - u.team)
			else:
				var ours: bool = u.team == player.team if player else false
				var what: String = "turret" if u.is_turret() else "reactor"
				hud.announce(("Your %s has been destroyed" if ours else "Enemy %s destroyed") % what)
			update_structure_vulnerability()


func _share_xp(u, to_team: int) -> void:
	if to_team < 0:
		return
	var near: Array = []
	for h in heroes:
		if h.team == to_team and h.alive and h.dist_to(u) <= D.XP_SHARE_RADIUS:
			near.append(h)
	if near.is_empty():
		return
	var each := float(u.xp_value) * (1.0 + 0.15 * (near.size() - 1)) / near.size()
	for h in near:
		h.gain_xp(int(each))


func update_structure_vulnerability() -> void:
	for t in [D.TEAM_BLUE, D.TEAM_RED]:
		var any_inhib_down := false
		for lane in ["top", "mid", "bot"]:
			var chain: Array = []
			for k in ["outer", "inner", "base", "inhib"]:
				for s in structures:
					if s.team == t and s.lane == lane and s.skind == k:
						chain.append(s)
			var first := true
			for s in chain:
				if s.alive:
					s.invulnerable = not first
					first = false
			for s in chain:
				if s.skind == "inhib" and not s.alive:
					any_inhib_down = true
		var nexus_towers_alive := 0
		for s in structures:
			if s.team == t and s.skind == "nexus_t":
				s.invulnerable = not any_inhib_down
				if s.alive:
					nexus_towers_alive += 1
		for s in structures:
			if s.team == t and s.skind == "nexus":
				s.invulnerable = nexus_towers_alive > 0


func respawn_inhib(s) -> void:
	s.alive = true
	s.hp = s.max_hp
	s.model.scale = Vector3.ONE
	if s.damage:
		s.damage.reset()
	update_structure_vulnerability()
	hud.announce("A reactor has come back online")


func respawn_hero(h) -> void:
	h.revive(h.spawn_point)
	if h == player:
		cam.look_at_point(h.global_position)


func finish_recall(h) -> void:
	fx.recall_cancel(h)
	fx.blink(h.global_position, D.TEAM_COLORS[h.team])
	h.global_position = h.spawn_point
	h.stop()
	fx.blink(h.global_position, D.TEAM_COLORS[h.team])
	if h == player:
		cam.look_at_point(h.global_position)


func on_level_up(h) -> void:
	fx.level_up(h)
	if h == player:
		hud.on_player_level()
	if h.bot != null:
		h.bot.spend_points()


## Voltaic Barrier struck back at an attacker.
func voltaic_zap(h, src) -> void:
	hazards.zap(h, src)


func on_ability_cast(h, slot: String) -> void:
	var a: Dictionary = h.spec.abilities[slot]
	var p: Vector3 = h.global_position
	match a.kind:
		"dash_strike", "leap_slam":
			sfx.at("steam", p, -2.0, 0.8)
			sfx.at("rocket", p, -8.0, 0.7)
		"dash_through":
			sfx.at("steam", p, -5.0, 1.1)
			sfx.at("blade", p, -4.0)
		"skillshot":
			if a.get("rocket", false):
				sfx.at("rocket", p, -1.0, 0.95)
				sfx.at("cannon", p, -8.0, 1.2)
			elif h.hero_id == "tesla":
				sfx.at("arc", p, -3.0)
				sfx.at("zap", p, -6.0, 0.8)
			else:
				sfx.at("harpoon", p, -1.0, 0.9)
		"barrage":
			sfx.at("field", p, -8.0, 0.6)
			sfx.at("steam", p, -6.0, 0.7)
		"field":
			sfx.at("field", p, -2.0, 0.8)
			sfx.at("zap", p, -8.0, 0.7)
		"chain":
			sfx.at("arc", p, 0.0, 0.85)
			sfx.at("zap", p, -4.0)
		"blink":
			sfx.at("field", p, -6.0, 1.3)
		"shield":
			sfx.at("field", p, -2.0, 0.9)
			sfx.at("latch", p, -6.0)
		"nova":
			sfx.at("clang", p, -1.0, 0.7)
			sfx.at("steam", p, -4.0, 0.9)
		"haste":
			sfx.at("steam", p, -3.0, 1.2)
		"execute":
			sfx.at("chop", p, -1.0, 0.8)
		"anchor_blink":
			sfx.at("steam", p, -6.0, 1.4)
		"clamps":
			sfx.at("latch", p, -2.0, 0.7)
			sfx.at("clang", p, -6.0, 1.3)
		"snipe", "oil", "voltaic", "hook", "jammer", "breach":
			pass   # hazards.gd plays these at the right moments
		_:
			sfx.at("steam", p, -6.0)


func _game_over(win_team: int) -> void:
	over = true
	winner = win_team
	if _simtest > 0.0:
		_sim_report()
		print("GAME OVER at %ds — winner: %s" % [int(time), "BLUE" if win_team == 0 else "RED"])
		get_tree().quit()
	hud.show_game_over(win_team == player.team)


# ---------------------------------------------------------------------------------------------
# Vision
# ---------------------------------------------------------------------------------------------

func _update_vision() -> void:
	var seers := [[], []]
	for u in units:
		if not is_instance_valid(u) or not u.alive:
			continue
		if u.team < 2 and u.kind != Unit.Kind.CAMP:
			seers[u.team].append(u)
	for t in [0, 1]:
		seers[t].append({"p": Vector2(map.fountains[t].x, map.fountains[t].z), "r": 30.0})
		seers[t].append_array(wards.seers_for(t))
	for u in units:
		if not is_instance_valid(u):
			continue
		for t in [0, 1]:
			if u.team == t or u.kind == Unit.Kind.STRUCTURE:
				u.visible_to[t] = true
				continue
			var vis := false
			var up: Vector2 = u.flat_pos()
			for s in seers[t]:
				if s is Dictionary:
					if up.distance_to(s.p) < s.r:
						vis = true
						break
				elif up.distance_to(s.flat_pos()) < s.sight:
					vis = true
					break
			u.visible_to[t] = vis
		if player != null and u.team != player.team and u.kind != Unit.Kind.STRUCTURE:
			u.visible = u.visible_to[player.team] and (u.alive or u.kind == Unit.Kind.HERO)
	if player != null:
		fog.update_vision(seers[player.team])


# ---------------------------------------------------------------------------------------------
# Player input
# ---------------------------------------------------------------------------------------------

var hovered = null

func _player_hover() -> void:
	hovered = pick_unit(get_viewport().get_mouse_position())


func ground_point(screen: Vector2) -> Vector3:
	var c: Camera3D = cam.camera
	var from := c.project_ray_origin(screen)
	var dir := c.project_ray_normal(screen)
	if absf(dir.y) < 0.0001:
		return Vector3.ZERO
	var t := -from.y / dir.y
	return from + dir * t


func pick_unit(screen: Vector2):
	var c: Camera3D = cam.camera
	var from := c.project_ray_origin(screen)
	var dir := c.project_ray_normal(screen)
	var best = null
	var best_t := INF
	var gp := ground_point(screen)
	for u in nearby_units(gp, 10.0):
		if u == player or not u.visible:
			continue
		var center: Vector3 = u.global_position + Vector3(0, u.height * 0.5, 0)
		var t := (center - from).dot(dir)
		var closest := from + dir * t
		var d := closest.distance_to(center)
		if d < u.radius + 0.6 and t < best_t:
			best_t = t
			best = u
	return best


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_F1 and controls:
		controls.toggle()
		get_viewport().set_input_as_handled()
		return
	if not started or over or player == null:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var k: int = event.physical_keycode
		var slot: String = {KEY_Q: "Q", KEY_W: "W", KEY_E: "E", KEY_R: "R"}.get(k, "")
		if slot != "":
			if event.ctrl_pressed:
				if player.rank_up(slot):
					hud.refresh()
			else:
				aiming_slot = slot
				hud.show_aim(slot)
			get_viewport().set_input_as_handled()
			return
		match k:
			KEY_A:
				attack_move = true
				hud.set_cursor_attack(true)
			KEY_S:
				player.stop()
			KEY_B:
				player.start_recall()
			KEY_P:
				hud.toggle_shop()
			KEY_TAB:
				hud.show_scoreboard(true)
			KEY_SPACE:
				cam.look_at_point(player.global_position)
			KEY_Y:
				cam.locked = not cam.locked
				hud.toast("Camera " + ("locked" if cam.locked else "unlocked"))
			KEY_1:
				player.use_repair()
			KEY_2:
				player.use_consumable("tonic")
			KEY_3:
				player.use_consumable("draught")
			KEY_4, KEY_G:
				# First press aims (range ring + preview), second press / left click places.
				if ward_aim:
					place_ward_at_cursor()
				else:
					begin_ward_aim()
			KEY_F:
				if not wards.strike_near(player):
					hud.toast("No enemy ward in reach")
			KEY_ESCAPE:
				if ward_aim:
					ward_aim = false
				elif aiming_slot != "":
					aiming_slot = ""
					hud.show_aim("")
				else:
					hud.toggle_menu()
	elif event is InputEventKey and not event.pressed:
		var k2: int = event.physical_keycode
		var slot2: String = {KEY_Q: "Q", KEY_W: "W", KEY_E: "E", KEY_R: "R"}.get(k2, "")
		if slot2 != "" and slot2 == aiming_slot:
			_cast_aimed(slot2)
		if k2 == KEY_TAB:
			hud.show_scoreboard(false)
	elif event is InputEventMouseButton and event.pressed:
		var mb: InputEventMouseButton = event
		if mb.button_index == MOUSE_BUTTON_RIGHT:
			if ward_aim:
				ward_aim = false
				get_viewport().set_input_as_handled()
				return
			aiming_slot = ""
			hud.show_aim("")
			attack_move = false
			hud.set_cursor_attack(false)
			var u = pick_unit(mb.position)
			if u != null and player.is_enemy(u) and u.targetable():
				if mb.shift_pressed and u.kind != Unit.Kind.STRUCTURE:
					# "Don't touch this one": stop hitting it and never auto-acquire it again
					# until it's clicked directly or something else is clicked.
					player.ignored = u
					if player.target == u:
						player.stop()
					hud.toast("Ignoring %s" % u.display_name)
				else:
					player.order_attack(u)
					fx.telegraph(u.global_position, u.radius + 0.8, 0.25, Color(1, 0.3, 0.25))
			else:
				var p := ground_point(mb.position)
				player.order_move(p)
				player.attack_move = false
				player.ignored = null
				_click_marker(p)
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			if ward_aim:
				place_ward_at_cursor()
			elif aiming_slot != "":
				_cast_aimed(aiming_slot)
			elif attack_move:
				player.ignored = null
				attack_move = false
				hud.set_cursor_attack(false)
				var p2 := ground_point(mb.position)
				var t = best_target_near(player, p2, 60.0, false)
				if t != null and Vector2(t.global_position.x - p2.x, t.global_position.z - p2.z).length() < 10.0:
					player.order_attack(t)
				else:
					player.order_move(p2)
					player.attack_move = true
				_click_marker(p2, Color(1, 0.35, 0.3))


func begin_ward_aim() -> void:
	if player == null:
		return
	if not wards.can_place(player):
		var c: Dictionary = wards.charges_of(player)
		hud.toast("No watch-lanterns ready (next in %ds)" % int(ceil(c.t)))
		return
	aiming_slot = ""
	hud.show_aim("")
	ward_aim = true


func place_ward_at_cursor() -> void:
	ward_aim = false
	if wards.place(player, ground_point(get_viewport().get_mouse_position())):
		hud.toast("Watch-lantern placed (%d left)" % wards.charges_of(player).n)
	else:
		hud.toast("No watch-lanterns ready")


func _cast_aimed(slot: String) -> void:
	aiming_slot = ""
	hud.show_aim("")
	var mp := get_viewport().get_mouse_position()
	var p := ground_point(mp)
	var u = pick_unit(mp)
	if not player.can_cast(slot):
		if player.ranks[slot] == 0:
			hud.toast("Ability not learned — Ctrl+%s or click +" % slot)
		elif player.cds[slot] > 0:
			hud.toast("%s on cooldown" % player.ability(slot).name)
		elif player.energy < float(player.ability(slot).get("cost", 0)):
			hud.toast("Not enough energy")
		return
	player.cast(slot, p, u)


func _click_marker(p: Vector3, col: Color = Color(0.4, 1.0, 0.5)) -> void:
	fx.telegraph(p, 0.9, 0.3, col)
