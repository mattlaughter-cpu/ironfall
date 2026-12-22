extends Node3D
## Ironfall match controller: builds the world, spawns everything, runs waves, resolves combat,
## rewards gold/xp, tracks vision, and routes player input.

const D = preload("res://scripts/data.gd")
const Kits = preload("res://scripts/kits.gd")
const Env = preload("res://scripts/world_env.gd")
const MapScript = preload("res://scripts/map.gd")
const Unit = preload("res://scripts/unit.gd")
const HeroScript = preload("res://scripts/hero.gd")
const TurretUnitScript = preload("res://scripts/turret_unit.gd")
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
const NetScript = preload("res://scripts/net.gd")
const LobbyScript = preload("res://scripts/net_lobby.gd")

var map
var fx
var cam
var hud
var controls   # controls & settings overlay (scripts/controls_menu.gd)
var fog
var wards
var pickups
var gates
var sfx        # sound manager (scripts/sfx.gd)
var hazards    # Deadeye / Hound ability world logic (scripts/hazards.gd)
var sun: DirectionalLight3D
var net                # online play (scripts/net.gd): host, friend or off
var lobby_ui           # lobby panel while friends gather (scripts/net_lobby.gd)
var net_units := {}    # net id -> unit; ids are the same on every machine
var _next_id := 1000   # ids for camp monsters and minions (heroes are 1-10, structures 100+)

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
var launch_at := 0.0          # bots and the first drone wave wait until this match-time (0 = already live)
var _launch_said := 0
const LAUNCH_HOLD := 52.0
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
	net = NetScript.new()
	net.name = "Net"
	net.game = self
	add_child(net)
	sun = Env.build(self)
	map = MapScript.new()
	map.name = "Map"
	add_child(map)
	map.build(1337)
	fx = FxScript.new()
	fx.name = "Fx"
	fx.game = self
	add_child(fx)
	var tfx = preload("res://scripts/target_fx.gd").new()
	tfx.name = "TargetFx"
	tfx.game = self
	add_child(tfx)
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
	gates = preload("res://scripts/gates.gd").new()
	gates.name = "Gates"
	gates.setup(self, map.gate_built)
	add_child(gates)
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
	net.host_lost.connect(_host_lost)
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
		elif a.begins_with("--gatetime="):
			# Jump the match clock so a gate contest is already live (screenshot / tests).
			time = float(a.trim_prefix("--gatetime="))
		elif a == "--gateshot":
			_gate_shot = true
		elif a.begins_with("--zoom="):
			_zoom = float(a.trim_prefix("--zoom="))
		elif a.begins_with("--abshot="):
			_abshot = a.trim_prefix("--abshot=")
		elif a.begins_with("--aim="):
			_aim_shot = a.trim_prefix("--aim=")
		elif a == "--rigshot":
			_rig_shot = true
		elif a == "--supertest":
			_force_super = true
		elif a == "--rigaim":
			_rig_aim = true
		elif a.begins_with("--rigyaw="):
			_rig_yaw = float(a.trim_prefix("--rigyaw="))
		elif a == "--host":
			_net_test = "host"
		elif a.begins_with("--join="):
			_net_test = a.trim_prefix("--join=")
		elif a.begins_with("--expect="):
			_net_expect = int(a.trim_prefix("--expect="))
		elif a.begins_with("--reportevery="):
			_report_every = float(a.trim_prefix("--reportevery="))
		elif a.begins_with("--openlobby="):
			_open_lobby = a.trim_prefix("--openlobby=")
		elif a == "--versus":
			net.versus = true
		elif a == "--projtest":
			_proj_test = true
		elif a == "--score":
			_score_shot = true
		elif a == "--buffs":
			_debug_buffs = true
		elif a == "--shop":
			_shot_shop = true
	if _net_test != "":
		_run_net_test()
	elif autostart != "":
		start_match(autostart)
		if _botplayer:
			player.bot = BotScript.new()
			player.bot.setup(player, self)
	else:
		hud.show_hero_select()
		if _open_lobby != "":
			open_lobby(_open_lobby == "host")
		if _shot_path != "":
			await get_tree().create_timer(2.0).timeout
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(_shot_path)
			print("saved ", _shot_path)
			get_tree().quit()


var _net_test := ""     # debug: "host" or an address to join, then play on automatically
var _net_expect := 1
var _open_lobby := ""
var _shot_path := ""
var _shot_at := 5.0
var _shot_done := false
var _cam_at := Vector3.INF
var _shot_shop := false
var _zoom := 1.0
var _simtest := 0.0
var _botplayer := false
var _report_t := 0.0
var _report_every := 180.0
var _inside_hits := 0
var _ward_test := false
var _gate_shot := false
var _rocket_test := 0
var _struct_hp := -1.0
var _buy_test := ""
var _debug_buffs := false
var paused := false   # single player: Esc pauses the match
var _scrap_test := -1.0   # debug: periodic scrap pops over nearby units (screenshots)
var _abshot := ""      # debug: stage one Deadeye/Hound ability for a screenshot
var debug_aim_at := Vector3.INF
var _aim_shot := ""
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
	# New heroes: generic staging. --abshot=<slot>:<delay> casts that slot toward an enemy 11 m away;
	# --abdist=<m> moves the enemy.
	if scene.contains(":"):
		var bits := scene.split(":")
		var dist := 11.0
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--abdist="):
				dist = float(a.trim_prefix("--abdist="))
		p.global_position = origin
		e.global_position = origin + fwd * dist
		e.max_hp = 99999.0
		e.hp = e.max_hp
		e.alive = true
		p.facing = atan2(fwd.x, fwd.z)
		var tgt: Vector3 = e.global_position
		for a2 in OS.get_cmdline_user_args():
			if a2.begins_with("--abhp="):
				p.hp = p.max_hp * float(a2.trim_prefix("--abhp="))
		p.cast(bits[0], tgt, e)
		cam.look_at_point(origin + fwd * dist * 0.55)
		for a3 in OS.get_cmdline_user_args():
			if a3.begins_with("--abzoom="):
				cam.zoom = float(a3.trim_prefix("--abzoom="))
		return
	match scene:
		"snipe":
			p.global_position = origin
			e.global_position = origin + fwd * 26.0
			p.cast("Q", e.global_position)
			p.target = e   # show the target marker
			cam.look_at_point(origin + fwd * 10.0)
		"ice":
			p.global_position = origin
			e.global_position = origin + fwd * 10.0
			p.facing = atan2(fwd.x, fwd.z)
			p.cast("Q", e.global_position)
			cam.look_at_point(origin + fwd * 6.0)
		"berg", "bergboom":
			p.global_position = origin
			e.global_position = origin + fwd * (30.0 if scene == "berg" else 11.0)
			p.facing = atan2(fwd.x, fwd.z)
			p.cast("R", origin + fwd * 30.0)
			cam.look_at_point(origin + fwd * 8.0)
		"flame":
			p.global_position = origin
			e.global_position = origin + fwd * 8.0
			p.facing = atan2(fwd.x, fwd.z)
			p.cast("Q", e.global_position)
			cam.look_at_point(origin + fwd * 7.0)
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

const HERO_POOLS := {"top": ["vanguard", "ironclad", "dozer", "hound", "ronin", "lodestone", "bellows", "rattler", "sledge", "odachi"], "jungle": ["razor", "hound", "ronin", "dozer", "sledge", "odachi"], "mid": ["tesla", "zephyr", "deadeye", "bellows", "icebox", "chrono", "tinker", "coil", "mantlet", "hex", "lark"], "bot": ["longbow", "deadeye", "rattler"], "support": ["vanguard", "zephyr", "ironclad", "salve", "lodestone", "icebox", "tinker", "aegis"]}
const HERO_ROLE := {"vanguard": "top", "razor": "jungle", "longbow": "bot", "tesla": "mid", "ironclad": "top", "dozer": "top", "zephyr": "mid", "deadeye": "bot", "hound": "jungle", "ronin": "top", "salve": "support", "lodestone": "top", "bellows": "mid", "icebox": "mid", "rattler": "bot", "tinker": "support", "chrono": "mid", "sledge": "top", "coil": "mid", "mantlet": "mid", "hex": "mid", "lark": "mid", "odachi": "top", "aegis": "support"}


func start_match(hero_id: String) -> void:
	if started:
		return
	begin_roster(build_roster([{"peer": 0, "hero": hero_id, "team": 0, "name": ""}]), 0)


## Who plays what. `humans` are the people at keyboards ({peer, hero, team, name}); everyone else
## on each team is a bot picked to suit the lane. Every machine in an online match gets this list.
func build_roster(humans: Array) -> Array:
	var roles := D.BOT_ROLES.duplicate()
	var out: Array = []
	for t in [D.TEAM_BLUE, D.TEAM_RED]:
		var slots: Array = []
		for i in roles.size():
			var role: String = roles[i]
			if role == "bot" and i == 4:
				role = "support"
			slots.append({"role": role, "human": null})
		var mine: Array = humans.filter(func(h): return h.team == t)
		for h in mine:
			var si := -1
			for i in slots.size():
				if slots[i].human == null and slots[i].role == HERO_ROLE[h.hero]:
					si = i
					break
			if si < 0:
				for i in slots.size():
					if slots[i].human == null:
						si = i
						break
			if si >= 0:
				slots[si].human = h
		var taken: Array = mine.map(func(h): return h.hero)
		for sl in slots:
			if sl.human != null:
				out.append({"id": sl.human.hero, "team": t, "role": sl.role, "peer": sl.human.peer, "name": sl.human.get("name", "")})
			else:
				var pool: Array = HERO_POOLS[sl.role].filter(func(x): return not x in taken)
				if pool.is_empty():
					pool = HERO_POOLS[sl.role]
				var id: String = pool[randi() % pool.size()]
				taken.append(id)
				out.append({"id": id, "team": t, "role": sl.role, "peer": -1, "name": ""})
	return out


## Build the heroes from a roster. `my_peer` picks which one is mine (0 in single player).
func begin_roster(roster: Array, my_peer: int) -> void:
	if started:
		return
	started = true
	var n := 0
	for r in roster:
		n += 1
		var mine: bool = r.peer == my_peer
		var h = _spawn_hero(r.id, r.team, r.role, mine, r.peer, n)
		if r.get("name", "") != "" and net.active():
			h.display_name = "%s (%s)" % [h.display_name, r.name]
		if mine:
			player = h
	if hud.select_screen:
		hud.select_screen.queue_free()
		hud.select_screen = null
	if lobby_ui:
		lobby_ui.queue_free()
		lobby_ui = null
	cam.follow = player
	cam.locked = bool(controls.settings.cam_lock)
	var spun: float = cam.begin_flyin(player.global_position)
	if spun > 0.0:
		launch_at = spun + LAUNCH_HOLD
		next_wave = launch_at
	hud.on_match_started()
	controls.apply()
	fog.enable(player.team)


func _spawn_hero(id: String, t: int, role: String, is_player: bool, peer: int = -1, nid: int = -1):
	var h = HeroScript.new()
	h.is_player = is_player
	h.remote_peer = peer if (net.is_host() and peer > 1) else 0
	h.role = role
	h.setup_hero(id, t, self)
	var f: Vector3 = map.fountains[t]
	var off := Vector3(randf_range(-4, 4), 0, randf_range(-4, 4))
	h.spawn_point = f + off
	add_child(h)
	h.global_position = h.spawn_point
	# A friend's hero is driven by their commands, and on a friend's own machine nothing thinks at all.
	if not is_player and peer < 0 and not net.is_client():
		h.bot = BotScript.new()
		h.bot.setup(h, self)
	register_unit(h, nid)
	heroes.append(h)
	units.append(h)
	return h


func register_unit(u, forced := -1) -> void:
	if forced >= 0:
		u.net_id = forced
	else:
		u.net_id = _next_id
		_next_id += 1
	net_units[u.net_id] = u


func _spawn_structures() -> void:
	for s in map.structure_spots:
		var st = StructureScript.new()
		st.setup_structure(s.team, s.kind, s.lane, self)
		add_child(st)
		st.global_position = s.pos
		register_unit(st, 100 + structures.size())
		structures.append(st)
		units.append(st)
	update_structure_vulnerability()


func _spawn_camps() -> void:
	for c in map.camp_spots:
		var rec := {"type": c.type, "pos": c.pos, "members": [], "respawn_t": -1.0}
		camps.append(rec)
		_fill_camp(rec)


func _fill_camp(rec: Dictionary) -> void:
	fill_camp(rec, [])


## Spawn a camp's monsters. A friend's game is told which ids the host gave them.
func fill_camp(rec: Dictionary, ids: Array) -> void:
	for old in rec.members:
		if is_instance_valid(old):
			units.erase(old)
			net_units.erase(old.net_id)
			old.queue_free()
	rec.members.clear()
	var new_ids: Array = []
	var n: int = D.CAMPS[rec.type].count
	for i in n:
		var m = MonsterScript.new()
		var off := Vector3.ZERO if n == 1 else Vector3(cos(i * TAU / n), 0, sin(i * TAU / n)) * 2.5
		m.setup_monster(rec.type, rec.pos + off, rec, self)
		add_child(m)
		m.global_position = rec.pos + off
		register_unit(m, ids[i] if i < ids.size() else -1)
		new_ids.append(m.net_id)
		rec.members.append(m)
		units.append(m)
	rec.respawn_t = -1.0
	net.ev("camp_fill", [camps.find(rec), new_ids])


# ---------------------------------------------------------------------------------------------
# Main loop
# ---------------------------------------------------------------------------------------------

func _process(delta: float) -> void:
	if paused:
		return
	if net.is_client():
		_client_process(delta)
		return
	if not started or over:
		_rebuild_grid()
		for s in structures:
			s.tick(0.0)
		return
	time += delta
	_launch_cues()
	if player != null and not has_meta("recallshot") and "--recallshot" in OS.get_cmdline_user_args() and time > 0.7:
		set_meta("recallshot", true)
		player.bot = null
		player.stop()
		player.start_recall()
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
	if has_meta("tt_hover"):
		hovered = get_meta("tt_hover")
	if _debug_buffs and player != null and time > 1.0:
		_debug_buffs = false
		for bk in ["power_cell", "colossus", "flask_might", "flask_swift", "draught"]:
			player.buffs[bk] = {"t": 200.0 if bk.begins_with("flask") else 70.0}
		player.silence_t = 3.0
		player.recompute()
	if _buy_test != "" and player != null and time > 1.0:
		# Debug: buy an item (and its lower tiers) to preview the purchase popup.
		var chain: Array = []
		var cur := _buy_test
		while cur != "":
			chain.push_front(cur)
			cur = D.ITEMS[cur].get("from", "")
		_buy_test = ""
		if D.ITEMS[chain[-1]].get("needs_built", false):
			player.items.append("plate2")   # debug: satisfy the build requirement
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
	if _gate_shot and player != null and gates and not gates.gates.is_empty() and time > 0.4:
		_gate_shot = false
		player.global_position = gates.gates[0].pos
		player.stop()
		cam.look_at_point(gates.gates[0].pos)
	if _aim_shot != "" and player != null and time > 0.5:
		var fwd := Vector3(-1, 0, 1).normalized()
		var origin := Vector3(-30, 0, 30)
		player.bot = null
		player.global_position = origin
		player.stop()
		player.facing = atan2(fwd.x, fwd.z)
		debug_aim_at = origin + fwd * 16.0
		if not has_meta("aimshot"):
			set_meta("aimshot", true)
			if player.skill_points < 1:
				player.skill_points += 1
			player.rank_up(_aim_shot)
		aiming_slot = _aim_shot
		hud.show_aim(_aim_shot)
		cam.look_at_point(origin + fwd * 8.0)
	if _abshot != "" and not has_meta("abshot") and time > 0.6:
		set_meta("abshot", true)
		_stage_ability(_abshot)
		if _abshot.contains(":"):
			_shot_at = time + float(_abshot.split(":")[1])
		else:
			_shot_at = time + 0.35 if _abshot == "snipe" else (time + 0.14 if _abshot == "hook" else (time + 1.8 if _abshot == "oil" else (time + 0.5 if _abshot == "flame" else (time + 0.8 if _abshot == "ice" else (time + 1.0 if _abshot == "berg" else (time + 1.7 if _abshot == "bergboom" else time + 1.0))))))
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
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--campitch="):
				cam.pitch_deg = float(a.trim_prefix("--campitch="))
				cam.lift = 2.2
			if a.begins_with("--kittier="):
				# Kit preview: give the player one item of that tier in every family its frame takes.
				var kt := int(a.trim_prefix("--kittier="))
				for fam in D.FRAMES[player.spec.frame].families:
					for id in D.ITEM_ORDER:
						var it: Dictionary = D.ITEMS[id]
						if it.family == fam and int(it.tier) == kt:
							player.items.append(id)
							player.mount_hardware(id)
							break
				player.recompute()
		if "--targettest" in OS.get_cmdline_user_args():
			# Two enemy heroes beside the player: one targeted, one under the mouse.
			var foes: Array = []
			for h in heroes:
				if player.is_enemy(h):
					foes.append(h)
			for k in mini(2, foes.size()):
				var f = foes[k]
				f.global_position = spot + (Vector3(6, 0, -3) if k == 0 else Vector3(-6, 0, -4))
				f.bot = null
				f.stop()
				f.hp = f.max_hp
			if foes.size() >= 2:
				player.target = foes[0]
				player.shown_target = foes[0]
				set_meta("tt_hover", foes[1])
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
			_report_t = _report_every
			_sim_report()
		if time >= _simtest:
			_sim_report()
			get_tree().quit()
	_rebuild_grid()
	_waves(delta)
	_camp_respawns(delta)
	# Passive scrap. Gold is a whole number, so the fractions are saved up until they add to one
	# (adding 0.03 to an int every frame used to round away to nothing).
	if time > 20.0:
		for h in heroes:
			h._gold_acc += D.PASSIVE_GOLD_PER_SEC * delta
			if h._gold_acc >= 1.0:
				var whole := int(h._gold_acc)
				h.gold += whole
				h._gold_acc -= whole
	var snapshot := units.duplicate()
	for u in snapshot:
		if is_instance_valid(u):
			u.tick(delta)
	_tick_walls(delta, true)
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
	gates.tick(delta)
	_player_hover()


## A friend's frame: nothing is decided here. Puppets glide to where the host put them.
func _client_process(delta: float) -> void:
	_rebuild_grid()
	if not started or over:
		return
	for u in units.duplicate():
		if is_instance_valid(u):
			u.puppet_tick(delta)
	_tick_walls(delta, false)
	for i in range(projectiles.size() - 1, -1, -1):
		var p = projectiles[i]
		if not p.tick(delta):
			p.queue_free()
			projectiles.remove_at(i)
	_vision_t -= delta
	if _vision_t <= 0.0:
		_vision_t = 0.12
		_client_vision()
	wards.tick(delta)
	pickups.tick(delta)
	gates.tick(delta)
	_player_hover()
	if _net_test != "":
		_net_drive(delta)
	if _shot_path != "" and not _shot_done and time >= _shot_at:
		_shot_done = true
		_take_shot()
	_report_t -= delta
	if _simtest > 0.0 and _report_t <= 0.0:
		_report_t = _report_every
		var me: String = "%s L%d g%d hp%d/%d @%s kda %d/%d/%d" % [player.hero_id, player.level, int(player.gold), int(player.hp), int(player.max_hp), str(player.global_position.round()), player.kills, player.deaths, player.assists]
		print("CLIENT VIEW me: ", me)
		_sim_report()
		if time >= _simtest:
			get_tree().quit()


## Which enemies I can see comes from the host; I only have to hide them and clear the fog.
func _client_vision() -> void:
	if player == null:
		return
	var pt: int = player.team
	var seers: Array = []
	for u in units:
		if not is_instance_valid(u):
			continue
		if u.team == pt and u.alive and u.kind != Unit.Kind.CAMP:
			seers.append(u)
		elif u.team != pt and u.kind != Unit.Kind.STRUCTURE:
			u.visible = u.visible_to[pt] and (u.alive or u.kind == Unit.Kind.HERO)
	seers.append({"p": Vector2(map.fountains[pt].x, map.fountains[pt].z), "r": 30.0})
	seers.append_array(wards.seers_for(pt))
	fog.update_vision(seers)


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
		if o.global_position.y > 2.6:
			continue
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
	if net.is_client():
		return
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


# --- Forcefield walls ----------------------------------------------------------------------------

var walls: Array = []   # {team, a, b (Vector2 ends), t, node}

func add_wall(hero, center: Vector3, along: Vector3, length: float, dur: float) -> void:
	if walls.is_empty():
		for u in units:
			u.set_meta("wall_prev", u.global_position)
	var half := along * (length * 0.5)
	var a := center - half
	var b := center + half
	walls.append({"team": hero.team, "a": Vector2(a.x, a.z), "b": Vector2(b.x, b.z), "t": dur,
		"node": fx.force_wall(center, along, length, dur, D.TEAM_COLORS[hero.team])})


## Does moving p0 -> p1 go through (or press further into) an enemy forcefield?
func wall_blocks(team: int, body: float, p0: Vector2, p1: Vector2) -> bool:
	for w in walls:
		if w.team == team:
			continue
		if Geometry2D.segment_intersects_segment(p0, p1, w.a, w.b) != null:
			return true
		var thick := 0.4 + body * 0.4
		var d1 := p1.distance_to(Geometry2D.get_closest_point_to_segment(p1, w.a, w.b))
		if d1 < thick and d1 < p0.distance_to(Geometry2D.get_closest_point_to_segment(p0, w.a, w.b)) - 0.001:
			return true
	return false


## Runs after every unit has moved, so it stops walking, dashes, blinks, pulls and shoves alike.
func _tick_walls(delta: float, enforce: bool) -> void:
	if walls.is_empty():
		return
	for i in range(walls.size() - 1, -1, -1):
		walls[i].t -= delta
		if walls[i].t <= 0.0:
			walls.remove_at(i)
	if not enforce:
		return
	for u in units:
		if not is_instance_valid(u) or not u.alive or u.kind == Unit.Kind.STRUCTURE:
			continue
		var was: Vector3 = u.get_meta("wall_prev", u.global_position)
		var p0 := Vector2(was.x, was.z)
		var p1: Vector2 = u.flat_pos()
		# Recalls and respawns jump across the map and are not "walking through".
		if p0.distance_to(p1) < 30.0 and wall_blocks(u.team, u.radius, p0, p1):
			var stop := p0
			for w in walls:
				var dir: Vector2 = (w.b - w.a).normalized()
				var slide: Vector2 = p0 + dir * (p1 - p0).dot(dir)
				if not wall_blocks(u.team, u.radius, p0, slide):
					stop = slide
					break
			u.global_position = _nav_flat(Vector3(stop.x, 0, stop.y))
			if u.get("dash") != null:
				u.dash = null
		u.set_meta("wall_prev", u.global_position)


func _nav_flat(at: Vector3) -> Vector3:
	var s := NavigationServer3D.map_get_closest_point(get_world_3d().navigation_map, at)
	return Vector3(s.x, 0, s.z)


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
			announce_all("Drone waves deployed")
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
	var m = make_minion(t, type, lane, 1.0 + time / 60.0 * 0.035, Vector3.INF)
	net.ev("spawn_minion", [m.net_id, t, type, lane, float(m.get_meta("_scale_used", 1.0)), m.global_position])


func make_minion(t: int, type: String, lane: String, scale: float, pos: Vector3, forced_id: int = -1):
	var pts: Array = map.lane_path(lane, t)
	var m = MinionScript.new()
	m.setup_minion(t, type, lane, pts, self, scale)
	m.set_meta("_scale_used", scale)
	add_child(m)
	if pos == Vector3.INF:
		var start: Vector3 = pts[0]
		var dir: Vector3 = (pts[1] - pts[0]).normalized()
		var side := Vector3(-dir.z, 0, dir.x)
		var nav_rid: RID = get_world_3d().navigation_map
		var sp := NavigationServer3D.map_get_closest_point(nav_rid, start + side * randf_range(-2.5, 2.5))
		pos = Vector3(sp.x, 0, sp.z)
	m.global_position = pos
	m.net_pos = pos
	register_unit(m, forced_id)
	units.append(m)
	return m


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
					announce_all("The Colossus has re-activated")


# ---------------------------------------------------------------------------------------------
# Combat
# ---------------------------------------------------------------------------------------------

func deal_damage(src, dst, amount: float, dtype: int, is_ability: bool) -> void:
	if net.is_client():
		return   # only the host resolves damage
	if dst == null or not is_instance_valid(dst) or not dst.alive:
		return
	var dmg := amount
	if src != null and is_instance_valid(src) and src.kind == Unit.Kind.HERO and src.buffs.has("colossus"):
		dmg *= 1.2
	if src != null and is_instance_valid(src) and src.kind == Unit.Kind.HERO and src.buffs.has("turret_mode"):
		dmg *= float(src.buffs.turret_mode.amp)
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
	if src != null and is_instance_valid(src) and not is_ability and src.kind == Unit.Kind.HERO and dst.alive and dst.kind != Unit.Kind.STRUCTURE:
		var hs: float = minf(0.4, float(src.bonus.get("hit_slow", 0.0)))
		if hs > 0.0:
			dst.apply_slow(hs, 1.5)
	if src != null and is_instance_valid(src) and not is_ability and src.lifesteal > 0.0 and src.alive:
		src.hp = minf(src.max_hp, src.hp + dealt * src.lifesteal)
	if src != null and is_instance_valid(src) and src.kind == Unit.Kind.HERO and src.alive and dst.kind != Unit.Kind.STRUCTURE:
		# Auxiliary vamp: physical vamp covers attacks and abilities, spell vamp covers magic abilities.
		# Full strength on heroes, a third of it on minions and camps.
		var vamp := 0.0
		if dtype == Unit.DmgType.PHYSICAL:
			vamp += src.phys_vamp
		if is_ability and dtype == Unit.DmgType.MAGIC:
			vamp += src.spell_vamp
		if vamp > 0.0 and dealt > 0.0:
			var heal: float = dealt * vamp * (1.0 if dst.kind == Unit.Kind.HERO else 0.34)
			src.hp = minf(src.max_hp, src.hp + heal)
			if src == player and heal >= 1.0:
				fx.float_text(src.global_position + Vector3(0, src.height + 0.4, 0), "+%d" % int(round(heal)), Color(0.55, 1.0, 0.5), 44)
	if player != null and (src == player or dst == player):
		var t: Array = _dmg_text(player, src, dst, dmg, dtype, is_ability)
		fx.float_text(t[0], t[1], t[2], t[3])
	if net.is_host():
		for h in heroes:
			if h.remote_peer > 1 and (src == h or dst == h):
				net.ev_to(h.remote_peer, "text", _dmg_text(h, src, dst, dmg, dtype, is_ability))


## [position, text, colour, size] for the floating number a given player sees.
func _dmg_text(viewer, src, dst, dmg: float, dtype: int, is_ability: bool) -> Array:
	var col := Color(1, 1, 1) if src == viewer else Color(1, 0.35, 0.3)
	if is_ability and src == viewer:
		col = Color(0.6, 0.85, 1.0)
	if dtype == Unit.DmgType.TRUE:
		col = Color(1, 0.95, 0.7)
	return [dst.global_position + Vector3(0, dst.height + 0.6, 0), str(int(round(dmg))), col, 72 if src == viewer and dst.kind == Unit.Kind.HERO else 56]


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
			"tesla":
				sfx.at("tesla", pos, -4.0)
				sfx.at("zap", pos, -12.0, 1.3)
			"icebox": sfx.at("cryo_shot", pos, -4.0)
			"rattler":
				sfx.at("rifle", pos, -5.0, 1.25)
				sfx.at("cannon", pos, -16.0, 2.0)
			"chrono":
				sfx.at("beam", pos, -6.0, 1.35)
				sfx.at("bell", pos, -20.0, 2.0)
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
		sfx.at("blaster", pos, -13.0, 1.0, 0.12)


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


# --- Rattler, Tinker, Chrono -------------------------------------------------------------------

## Cluster Bomb: a canister lobbed from `from` bursts over `to` into `n` blinking bomblets that
## scatter round it, bounce once and blow.
func cluster_bomb(hero, from: Vector3, to: Vector3, radius: float, n: int, dmg: float, blast: float, slow: float, slow_t: float) -> void:
	var col: Color = D.TEAM_COLORS[hero.team]
	var dist := Vector2(to.x - from.x, to.z - from.z).length()
	var t_fly := clampf(dist / 24.0, 0.35, 0.95)
	var burst := Vector3(to.x, 3.4, to.z)
	var can: Node3D = fx.make_canister(col)
	can.global_position = from
	sfx.at("cannon", from, -7.0, 1.6)
	sfx.at("steam", from, -10.0, 1.5)
	var hump := 2.5 + dist * 0.14
	var tw := create_tween()
	tw.tween_method(func(t: float):
		if not is_instance_valid(can):
			return
		var p := from.lerp(burst, t)
		p.y += 4.0 * hump * t * (1.0 - t)
		can.global_position = p
		can.rotation.x += 0.3, 0.0, 1.0, t_fly)
	tw.tween_callback(func():
		if is_instance_valid(can):
			can.queue_free()
		cluster_burst(hero, burst, to, radius, n, dmg, blast, slow, slow_t, true))


## The airburst: bomblets spread over a sunflower pattern (even coverage, no clumps) seeded from
## the target point, so host and clients see the same pattern.
func cluster_burst(hero, burst_pos: Vector3, center: Vector3, radius: float, n: int, dmg: float, blast: float, slow: float, slow_t: float, knock: bool = false) -> void:
	fx.cluster_pop(burst_pos)
	if hero == player or (is_instance_valid(player) and player.global_position.distance_to(center) < 16.0):
		shake(0.08)
	var r := RandomNumberGenerator.new()
	r.seed = hash(Vector2i(int(round(center.x * 4.0)), int(round(center.z * 4.0))))
	var a0 := r.randf() * TAU
	var knocked := {}   # one knock-up per enemy per cast, however many bomblets land on them
	for i in n:
		var rr := radius * sqrt((float(i) + 0.5) / float(n)) * r.randf_range(0.85, 1.1)
		var ang := a0 + float(i) * 2.3999632 + r.randf_range(-0.2, 0.2)
		var drop := {
			"land": Vector3(center.x + cos(ang) * rr, 0.0, center.z + sin(ang) * rr),
			"fly": r.randf_range(0.3, 0.5),
			"hop": r.randf_range(0.14, 0.24),
		}
		drop["fuse"] = float(drop.fly) + float(drop.hop) + r.randf_range(0.0, 0.2)
		fx.bomblet(burst_pos, drop.land, drop.fly, drop.hop, drop.fuse)
		fx.telegraph(drop.land, blast, drop.fuse, Color(1.0, 0.22, 0.12))
		get_tree().create_timer(drop.fuse).timeout.connect(func():
			var land: Vector3 = drop.land
			fx.mini_blast(land, blast)
			if not is_instance_valid(hero):
				return
			for o in enemies_near(hero, land, blast):
				deal_damage(hero, o, dmg * (0.5 if o.kind == Unit.Kind.STRUCTURE else 1.0), Unit.DmgType.PHYSICAL, true)
				if o.kind != Unit.Kind.STRUCTURE and is_instance_valid(o) and o.alive and not net.is_client():
					if slow > 0.0:
						o.apply_slow(slow, slow_t)
					if knock and not knocked.has(o):
						knocked[o] = true
						o.apply_knockup(0.9, 2.2))


## Gatling Gunship: a zeppelin roars in from behind the hero along `dir` with three gatling guns
## under the gondola. While it is over the strike line every gun hoses rounds into a splash area
## beneath and just ahead of the ship, so the whole zone gets chewed up as it passes.
func airstrike(hero, origin: Vector3, dir: Vector3, length: float, guns: int, rate: float, radius: float, dmg: float, blast: float) -> void:
	var col: Color = D.TEAM_COLORS[hero.team]
	var height := 15.0
	var speed := 17.0
	var o2 := Vector3(origin.x, 0, origin.z)
	var start := o2 - dir * 16.0
	var end := o2 + dir * (length + 16.0)
	var total := start.distance_to(end) / speed
	var ship: Node3D = fx.make_zeppelin(col)
	ship.global_position = start + Vector3(0, height, 0)
	ship.global_basis = Basis.looking_at(dir, Vector3.UP)
	var tw := create_tween()
	tw.tween_property(ship, "global_position", end + Vector3(0, height + 2.0, 0), total)
	get_tree().create_timer(total + 0.4).timeout.connect(func():
		if is_instance_valid(ship):
			sfx.detach_loop(ship, "gunship")
			ship.queue_free())
	sfx.at("field", origin, 0.0, 0.35)
	sfx.at("steam", origin, -2.0, 0.45)
	sfx.attach_loop(ship, "minigun_fire", -3.0, "gunship")
	sfx.set_loop_level(ship, 0.0, "gunship")
	hud_say_bomb(hero)
	var side := Vector3(-dir.z, 0, dir.x)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector2i(int(origin.x * 3.0), int(origin.z * 3.0)))
	var acc := {"t": 0.0, "rem": 0.0}
	var burn := func(t: float):
		if not is_instance_valid(ship):
			return
		var s_along := speed * t - 16.0
		var firing: bool = s_along >= -4.0 and s_along <= length + 4.0
		sfx.set_loop_level(ship, 1.0 if firing else 0.0, "gunship")
		var dt: float = t - float(acc.t)
		acc.t = t
		if not firing or dt <= 0.0:
			return
		acc.rem = float(acc.rem) + dt
		var rounds := int(float(acc.rem) / rate)
		acc.rem = float(acc.rem) - float(rounds) * rate
		for gi in guns:
			var gx := (float(gi) - float(guns - 1) * 0.5) * 2.4
			var muzzle: Vector3 = ship.global_position + side * gx * 1.15 + Vector3(0, -4.0, 0) + dir * 0.4
			for k in rounds:
				var a := rng.randf() * TAU
				var rr := radius * sqrt(rng.randf())
				var ground := Vector3(ship.global_position.x, 0, ship.global_position.z) + dir * 5.0 + Vector3(cos(a), 0, sin(a)) * rr
				fx.strafe_round(muzzle, ground)
				var hit_t := 0.1 + rng.randf() * 0.04
				get_tree().create_timer(hit_t).timeout.connect(func():
					if not is_instance_valid(hero):
						return
					for o in enemies_near(hero, ground, blast):
						deal_damage(hero, o, dmg * (0.5 if o.kind == Unit.Kind.STRUCTURE else 1.0), Unit.DmgType.PHYSICAL, true))
	create_tween().tween_method(burn, 0.0, total, total)


func hud_say_bomb(hero) -> void:
	if hud and is_instance_valid(player) and hero.team != player.team:
		hud.toast("Incoming zeppelin!")


## Tinker's turrets: a little steam gun (or Big Bertha) that shoots the nearest enemy (heroes
## first) every `rate` seconds until it runs out of steam.
func deploy_turret(hero, pos: Vector3, big: bool, dur: float, dmg: float, rate: float, reach: float, splash: float, max_n: int, hp_v: float = 300.0) -> void:
	var col: Color = D.TEAM_COLORS[hero.team]
	var key := "turrets_big" if big else "turrets"
	var list: Array = (hero.get_meta(key, []) as Array).filter(func(x): return is_instance_valid(x) and x.alive)
	while list.size() >= maxi(1, max_n):
		var old = list.pop_front()
		old.expire()
	var t: Node3D = fx.make_turret(big, col)
	# The turret is a real unit with hit points: enemies can shoot it down.
	var u = TurretUnitScript.new()
	u.setup_turret(hero.team, big, hp_v, 18.0 if not big else 30.0, self, hero)
	add_child(u)
	u.global_position = Vector3(pos.x, 0, pos.z)
	t.get_parent().remove_child(t)
	u.add_child(t)
	t.position = Vector3.ZERO
	u.turret_model = t
	units.append(u)
	if is_instance_valid(hero):
		t.rotation.y = hero.facing
	fx.turret_drop(t, big)
	list.append(u)
	hero.set_meta(key, list)
	var timer := Timer.new()
	timer.wait_time = rate
	timer.autostart = true
	u.add_child(timer)
	timer.timeout.connect(func():
		if not is_instance_valid(u) or not u.alive or not is_instance_valid(t) or not is_instance_valid(hero) or over:
			return
		if u.is_stunned():
			return
		var best = null
		var bd := INF
		for o in enemies_near(hero, t.global_position, reach):
			if o.kind == Unit.Kind.STRUCTURE:
				continue
			var d := Vector2(o.global_position.x - t.global_position.x, o.global_position.z - t.global_position.z).length()
			if o.kind == Unit.Kind.HERO:
				d -= 4.0
			if d < bd:
				bd = d
				best = o
		if best == null:
			return
		var head: Node3D = t.get_meta("head")
		var tp: Vector3 = best.global_position
		head.global_rotation.y = atan2(tp.x - t.global_position.x, tp.z - t.global_position.z)
		var muzzle: Vector3 = (t.get_meta("muzzle") as Node3D).global_position
		if big:
			var fly := 0.75
			fx.mortar_shell(muzzle, tp, fly)
			sfx.at("cannon", muzzle, -2.0, 0.75)
			fx.muzzle(muzzle, Color(1.0, 0.7, 0.3))
			var tgt_pos := tp
			get_tree().create_timer(fly).timeout.connect(func():
				fx.explosion(tgt_pos + Vector3(0, 0.4, 0), 2.2, col)
				if is_instance_valid(player) and player.global_position.distance_to(tgt_pos) < 14.0:
					shake(0.1)
				if not is_instance_valid(hero):
					return
				for o in enemies_near(hero, tgt_pos, splash):
					if o.kind != Unit.Kind.STRUCTURE:
						deal_damage(hero, o, dmg, Unit.DmgType.MAGIC, true))
		else:
			fx.turret_shot(muzzle, best.global_position + Vector3(0, best.height * 0.5, 0), col)
			sfx.at("rifle", muzzle, -10.0, 1.5)
			deal_damage(hero, best, dmg, Unit.DmgType.MAGIC, true))
	var wu := weakref(u)
	get_tree().create_timer(dur).timeout.connect(func():
		var uu = wu.get_ref()
		if uu != null and is_instance_valid(uu):
			uu.expire())


## Stop the Clock: a clock face winds up on the ground; when it strikes, every enemy inside is
## frozen in time, and when time restarts all the damage lands at once.
func time_stop(hero, pos: Vector3, radius: float, delay: float, stun: float, dmg: float) -> void:
	fx.clock_face(pos, radius, delay, stun)
	sfx.at("charge", pos, -2.0, 0.55)
	sfx.at("field", pos, -6.0, 0.6)
	get_tree().create_timer(delay).timeout.connect(func():
		sfx.at("bell", pos, 2.0, 0.5)
		sfx.at("glitch", pos, -4.0, 0.7)
		if is_instance_valid(player) and player.global_position.distance_to(pos) < radius + 12.0:
			shake(0.12)
		if not is_instance_valid(hero):
			return
		var caught: Array = []
		for o in enemies_near(hero, pos, radius):
			if o.kind == Unit.Kind.STRUCTURE:
				continue
			o.apply_stun(stun)
			fx.stasis(o, stun)
			caught.append(o)
		get_tree().create_timer(stun).timeout.connect(func():
			sfx.at("glass", pos, 0.0, 0.7)
			sfx.at("bell", pos, -4.0, 0.75)
			fx.shockwave(pos, radius, Color(1.0, 0.8, 0.35))
			for o in caught:
				if is_instance_valid(o) and o.alive and is_instance_valid(hero):
					deal_damage(hero, o, dmg, Unit.DmgType.MAGIC, true)
					fx.slash(o.global_position + Vector3(0, o.height * 0.45, 0), Color(1.0, 0.85, 0.4))))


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
		fx.lightning(from, to, Color(0.6, 0.85, 1.0))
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
	if net.is_client():
		# The host already did the bookkeeping; this copy only needs to disappear.
		if u.kind == Unit.Kind.MINION:
			units.erase(u)
			net_units.erase(u.net_id)
		return
	net.ev("died", [u.net_id])
	var credit = _credited_hero(u, killer)
	match u.kind:
		Unit.Kind.MINION:
			units.erase(u)
			net_units.erase(u.net_id)
			if credit != null and killer == credit:
				credit.gold += u.gold_value
				credit.cs += 1
				_scrap_remote(credit, u, u.gold_value)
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
				_scrap_remote(credit, u, cg, u.ctype == "boss")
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
						announce_team(credit.team, "%s claimed a Power Cell" % credit.display_name, "")
					if D.CAMPS[rec.type].get("boss", false):
						for h in heroes:
							if h.team == credit.team and h.alive:
								h.buffs["colossus"] = {"t": 150.0}
								h.gold += 250
						announce_team(credit.team, "Your team destroyed the Colossus!", "Enemy team destroyed the Colossus!")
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
				announce_all("FIRST BLOOD")
			if credit != null:
				credit.kills += 1
				credit.gold += bounty
				credit.gain_xp(int(u.level * 40 + 60))
				_scrap_remote(credit, u, bounty, true)
				if credit == player:
					fx.scrap_pop(_scrap_at(u), bounty, true)
			for a in assisters:
				a.assists += 1
				a.gold += int(150.0 / maxf(1, assisters.size()))
				a.gain_xp(int(u.level * 25 + 30))
			hud.kill_feed(credit, u, assisters.size())
			net.ev("feed", [net.id_of(credit), u.net_id, assisters.size()])
			if u == player:
				hud.announce("You have been destroyed")
			elif credit == player:
				hud.announce("You destroyed %s" % u.display_name)
			if u.remote_peer > 1:
				net.ev_to(u.remote_peer, "say", ["You have been destroyed"])
			elif credit != null and credit.remote_peer > 1:
				net.ev_to(credit.remote_peer, "say", ["You destroyed %s" % u.display_name])
			u.recent_hero_hits.clear()
		Unit.Kind.STRUCTURE:
			if credit != null:
				credit.gold += u.gold_value
				_scrap_remote(credit, u, u.gold_value, true)
				if credit == player:
					fx.scrap_pop(_scrap_at(u), u.gold_value, true)
					sfx.ui("coins", -8.0, 0.9)
			for h in heroes:
				if h.team != u.team:
					h.gold += D.STRUCTURES[u.skind].team_gold
			if u.skind == "nexus":
				_game_over(1 - u.team)
			else:
				var what: String = "turret" if u.is_turret() else "reactor"
				announce_team(u.team, "Your %s has been destroyed" % what, "Enemy %s destroyed" % what)
			update_structure_vulnerability()


## A friend who earned the scrap sees the pop over the unit, same as the host does.
func _scrap_remote(credit, u, value: int, big: bool = false) -> void:
	if credit != null and credit.remote_peer > 1:
		net.ev_to(credit.remote_peer, "scrap", [_scrap_at(u), value, big])


## Messages everyone sees.
func announce_all(text: String) -> void:
	hud.announce(text)
	net.ev("say", [text])


## Host plays an announcer line and forwards the id. Clients only play what they are sent.
func voice(id: String) -> void:
	if get("sfx") and sfx:
		sfx.voice(id)
	net.ev("voice", [id])


func _launch_cues() -> void:
	if launch_at <= 0.0 or _launch_said >= 3:
		return
	var spun: float = launch_at - LAUNCH_HOLD
	if _launch_said < 1 and time >= spun:
		_launch_said = 1
		hud.announce("Stand by. The mechs launch in 0:52.")
		voice("launch_hold")
	if _launch_said < 2 and time >= launch_at - 15.0:
		_launch_said = 2
		hud.announce("Launching soon.")
		voice("launch_soon")
	if _launch_said < 3 and time >= launch_at:
		_launch_said = 3
		hud.announce("The mechs have launched.")
		voice("launch_now")


## Messages worded from each side's point of view: `ours` for the subject's team, `theirs` for the rest.
func announce_team(subject_team: int, ours: String, theirs: String) -> void:
	var txt: String = ours if player == null or subject_team == player.team else theirs
	if txt != "":
		hud.announce(txt)
	net.ev("say2", [subject_team, ours, theirs])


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
	net.ev("recall_done", [h.net_id])
	fx.recall_cancel(h)
	fx.blink(h.global_position, D.TEAM_COLORS[h.team])
	h.global_position = h.spawn_point
	h.stop()
	fx.blink(h.global_position, D.TEAM_COLORS[h.team])
	if h == player:
		cam.look_at_point(h.global_position)


func on_level_up(h) -> void:
	net.ev("level", [h.net_id])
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
				sfx.at("tesla", p, -1.0, 0.85)
				sfx.at("arc", p, -6.0)
			elif ProjectileScript.skill_style_for(h) == "lance":
				sfx.at("charge", p, -8.0, 1.6)
				sfx.at("beam", p, -1.0, 0.75)
			else:
				sfx.at("harpoon", p, -1.0, 0.9)
		"barrage":
			sfx.at("field", p, -8.0, 0.6)
			sfx.at("steam", p, -6.0, 0.7)
		"field":
			sfx.at("field", p, -2.0, 0.8)
			sfx.at("tesla", p, -6.0, 0.7)
		"chain":
			sfx.at("tesla", p, 0.0, 0.75)
			sfx.at("arc", p, -3.0, 0.85)
			sfx.at("zap", p, -6.0)
		"icebeam":
			sfx.at("ray_cryo", p, 0.0, 1.0, 0.04)
		"blink":
			sfx.at("field", p, -6.0, 1.3)
		"shield":
			sfx.at("field", p, -2.0, 0.9)
			sfx.at("latch", p, -6.0)
		"nova":
			sfx.at("clang", p, -1.0, 0.7)
			sfx.at("steam", p, -4.0, 0.9)
		"aid":
			sfx.at("field", p, -5.0, 1.5)
		"ally_shield":
			sfx.at("field", p, -3.0, 1.0)
		"wall":
			sfx.at("field", p, 1.0, 0.55)
			sfx.at("clang", p, -4.0, 0.5)
		"haste":
			sfx.at("steam", p, -3.0, 1.2)
		"empower":
			sfx.at("blade", p, -2.0, 0.8)
			sfx.at("latch", p, -8.0, 1.4)
		"blade_storm":
			sfx.at("charge", p, -4.0, 1.4)
			sfx.at("blade", p, 0.0, 0.7)
		"execute":
			sfx.at("chop", p, -1.0, 0.8)
		"anchor_blink":
			sfx.at("steam", p, -6.0, 1.4)
		"clamps":
			sfx.at("latch", p, -2.0, 0.7)
			sfx.at("clang", p, -6.0, 1.3)
		"snipe", "oil", "voltaic", "hook", "jammer", "breach", "gatling", "cluster", "airstrike", "turret", "timestop":
			pass   # hazards.gd / fx.gd play these at the right moments
		"pendulum":
			sfx.at("metal", p, -6.0, 1.4)
		"rewind":
			pass
		_:
			sfx.at("steam", p, -6.0)


## The host closed the game or the connection dropped: stop the match and go back to the title.
func _host_lost() -> void:
	if not started:
		return
	over = true
	hud.announce("The host left the game")
	await get_tree().create_timer(3.0).timeout
	get_tree().reload_current_scene()


func net_game_over(win_team: int) -> void:
	over = true
	winner = win_team
	hud.show_game_over(win_team == player.team)


func _game_over(win_team: int) -> void:
	net.ev("over", [win_team])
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
	hovered = get_meta("tt_hover") if has_meta("tt_hover") else pick_unit(get_viewport().get_mouse_position())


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


func toggle_pause() -> void:
	if not started or over or net.active():
		return
	paused = not paused
	get_tree().paused = paused
	# This node reads the keyboard. If the tree pause froze it too, Esc could never unpause.
	process_mode = Node.PROCESS_MODE_ALWAYS if paused else Node.PROCESS_MODE_INHERIT
	if hud:
		hud.set_paused(paused)


func _unhandled_input(event: InputEvent) -> void:
	if paused:
		# Only Esc does anything while paused: it resumes.
		if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_ESCAPE:
			toggle_pause()
			get_viewport().set_input_as_handled()
		return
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
				if player.net_remote():
					net.send_cmd("stop", [])
				player.stop()
			KEY_B:
				if player.recall_t >= 0.0:
					player.cancel_recall()
				else:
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
				if player.net_remote():
					net.send_cmd("wardhit", [])
				elif not wards.strike_near(player):
					hud.toast("No enemy ward in reach")
			KEY_ESCAPE:
				if not net.active() and started and not over and not ward_aim and aiming_slot == "" and not hud.shop.visible:
					toggle_pause()
					get_viewport().set_input_as_handled()
					return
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
					if player.net_remote():
						net.send_cmd("ignore", [u.net_id])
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
				elif player.net_remote():
					net.send_cmd("amove", [p2])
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
	if player.net_remote():
		if wards.can_place(player):
			net.send_cmd("ward", [ground_point(get_viewport().get_mouse_position())])
			hud.toast("Watch-lantern placed")
		else:
			hud.toast("No watch-lanterns ready")
		return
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


# ---------------------------------------------------------------------------------------------
# Online lobby
# ---------------------------------------------------------------------------------------------

func open_lobby(hosting: bool, address: String = "") -> void:
	if lobby_ui:
		lobby_ui.queue_free()
	lobby_ui = LobbyScript.new()
	lobby_ui.setup(self, hosting, address)
	hud.root.add_child(lobby_ui)


## Debug: --host --expect=N starts a match when N friends have joined; --join=IP connects to one.
func _run_net_test() -> void:
	net.my_name = "Test%d" % (randi() % 90 + 10)
	net.my_hero = autostart if autostart != "" else "vanguard"
	if _net_test == "host":
		if not net.host_game():
			print("HOST FAILED ", net.info)
			get_tree().quit()
			return
		print("HOSTING; waiting for %d friend(s)" % _net_expect)
		while net.lobby.size() < _net_expect + 1:
			await get_tree().create_timer(0.3).timeout
		await get_tree().create_timer(1.0).timeout
		net.host_start()
		if _botplayer:
			player.bot = BotScript.new()
			player.bot.setup(player, self)
	else:
		net.join_failed.connect(func(m):
			print("JOIN FAILED ", m)
			get_tree().quit())
		net.host_lost.connect(func():
			print("HOST LOST")
			get_tree().quit())
		net.join_game(_net_test)
		print("JOINING ", _net_test)


var _drive_t := 2.0
var _drive_n := 0


## Debug: a scripted friend that walks up the middle lane and fires its abilities.
func _net_drive(delta: float) -> void:
	if player == null or not player.alive:
		return
	_drive_t -= delta
	if _drive_t > 0.0:
		return
	_drive_t = 2.5
	_drive_n += 1
	for sl in ["Q", "W", "E"]:
		if player.can_rank_up(sl):
			player.rank_up(sl)
	if _drive_n == 1:
		player.buy("ball1" if player.spec.frame in ["artillery", "marksman", "crawler", "aero"] else "melee1")
	var dir := -1.0 if player.team == 0 else 1.0
	var tgt := Vector3(player.global_position.x * 0.5, 0, 90.0 * dir * 0.35 * float(_drive_n % 4 + 1))
	player.order_move(tgt)
	if _drive_n % 2 == 0:
		var e = best_target_near(player, player.global_position, 30.0, true)
		if e != null:
			player.cast("Q", e.global_position, e)
	if _drive_n == 3:
		player.start_recall()


func _exit_tree() -> void:
	Kits.clear()
