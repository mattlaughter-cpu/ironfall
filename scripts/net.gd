extends Node
## Online play. One player hosts, friends connect by IP (UDP port 7777).
##
## The host runs the whole match exactly as single player does. Each friend drives one hero:
## their clicks and key presses travel to the host as small commands, and the host sends back
##  - snapshots (15 Hz): where every unit is, its health and whether it is alive or visible,
##  - hero details (5 Hz): level, scrap, cooldowns, items and the stats derived from them,
##  - events: things that happen once (an attack starts, a spell is cast, a unit dies, a wave spawns).
## A friend's game builds the same map and units but never decides anything: it moves puppets to
## where the host says they are and replays attacks and spells so they look and sound right.

const D = preload("res://scripts/data.gd")
const Unit = preload("res://scripts/unit.gd")

const PORT := 7777
const VERSION := "1.15.0"
const SNAP_HZ := 15.0
const DETAIL_HZ := 5.0
const MAX_FRIENDS := 9
const REC := 15            # bytes per unit in a snapshot
const PER_PACKET := 85     # 85 x 15 stays under the 1392-byte network frame

enum Mode { OFF, HOST, CLIENT }

signal lobby_changed
signal join_failed(msg: String)
signal joined
signal host_lost

var game: Node
var mode := Mode.OFF
var my_name := "Player"
var my_hero := "vanguard"
var versus := false              # friends alternate between the enemy team and mine
var lobby := {}                  # peer id -> {"name", "hero"}  (the host is 1)
var info := ""                   # status line for the lobby screen
var public_ip := ""
var local_ips: Array = []
var _snap_t := 0.0
var _seq := 0
var _detail_t := 0.0
var _upnp: UPNP
var _wired := false
var _upnp_done := false


func is_host() -> bool:
	return mode == Mode.HOST


func is_client() -> bool:
	return mode == Mode.CLIENT


func active() -> bool:
	return mode != Mode.OFF


func my_id() -> int:
	return multiplayer.get_unique_id() if mode != Mode.OFF else 0


func id_of(u) -> int:
	return u.net_id if u != null and is_instance_valid(u) else -1


func unit_of(id: int):
	var u = game.net_units.get(id)
	return u if u != null and is_instance_valid(u) else null


func _wire() -> void:
	if _wired:
		return
	_wired = true
	multiplayer.peer_connected.connect(_peer_in)
	multiplayer.peer_disconnected.connect(_peer_out)
	multiplayer.connected_to_server.connect(_connected)
	multiplayer.connection_failed.connect(func(): _drop(); join_failed.emit("Could not reach the host. Check the address, and that the host's router forwards UDP port %d." % PORT))
	multiplayer.server_disconnected.connect(func():
		_drop()
		host_lost.emit())


func _drop() -> void:
	mode = Mode.OFF
	multiplayer.multiplayer_peer = null
	lobby.clear()


# ---------------------------------------------------------------------------------------------
# Lobby
# ---------------------------------------------------------------------------------------------

func host_game() -> bool:
	_wire()
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(PORT, MAX_FRIENDS, 3)
	if err != OK:
		info = "Could not open UDP port %d (error %d). Is another copy of Ironfall already hosting?" % [PORT, err]
		return false
	multiplayer.multiplayer_peer = peer
	mode = Mode.HOST
	lobby = {1: {"name": my_name, "hero": my_hero}}
	info = "Waiting for friends…"
	_find_addresses()
	return true


func join_game(address: String) -> void:
	_wire()
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(address.strip_edges(), PORT, 3)
	if err != OK:
		join_failed.emit("Bad address: %s" % address)
		return
	multiplayer.multiplayer_peer = peer
	mode = Mode.CLIENT
	info = "Connecting…"


func leave() -> void:
	if mode != Mode.OFF:
		_drop()


func set_hero(id: String) -> void:
	my_hero = id
	if mode == Mode.HOST:
		lobby[1].hero = id
		_send_lobby()
	elif mode == Mode.CLIENT:
		s_pick.rpc_id(1, id)


func set_versus(v: bool) -> void:
	versus = v
	if mode == Mode.HOST:
		_send_lobby()


func _connected() -> void:
	s_hello.rpc_id(1, VERSION, my_name, my_hero)


func _peer_in(_id: int) -> void:
	pass   # the friend introduces itself with s_hello


func _peer_out(id: int) -> void:
	if mode != Mode.HOST:
		return
	lobby.erase(id)
	if game.started:
		# A friend left mid-match: their hero carries on under bot control.
		for h in game.heroes:
			if h.remote_peer == id:
				h.remote_peer = 0
				h.bot = game.BotScript.new()
				h.bot.setup(h, game)
				game.hud.toast("%s disconnected, a bot took over" % h.display_name)
	else:
		_send_lobby()


func _send_lobby() -> void:
	lobby_changed.emit()
	if mode == Mode.HOST:
		c_lobby.rpc(lobby, versus)


@rpc("any_peer", "call_remote", "reliable")
func s_hello(version: String, pname: String, hero: String) -> void:
	if mode != Mode.HOST:
		return
	var id := multiplayer.get_remote_sender_id()
	var why := ""
	if version != VERSION:
		why = "Version mismatch: the host has %s, you have %s. Download the latest release." % [VERSION, version]
	elif game.started:
		why = "That match has already started."
	elif lobby.size() > MAX_FRIENDS:
		why = "The lobby is full."
	if why != "":
		c_reject.rpc_id(id, why)
		get_tree().create_timer(0.5).timeout.connect(func():
			if multiplayer.multiplayer_peer != null:
				(multiplayer.multiplayer_peer as ENetMultiplayerPeer).disconnect_peer(id))
		return
	lobby[id] = {"name": pname.left(16), "hero": hero if D.HEROES.has(hero) else "vanguard"}
	_send_lobby()


@rpc("any_peer", "call_remote", "reliable")
func s_pick(hero: String) -> void:
	if mode != Mode.HOST or game.started:
		return
	var id := multiplayer.get_remote_sender_id()
	if lobby.has(id) and D.HEROES.has(hero):
		lobby[id].hero = hero
		_send_lobby()


@rpc("authority", "call_remote", "reliable")
func c_lobby(l: Dictionary, vs: bool) -> void:
	lobby = l
	versus = vs
	info = "Connected. Waiting for the host to start…"
	joined.emit()
	lobby_changed.emit()


@rpc("authority", "call_remote", "reliable")
func c_reject(msg: String) -> void:
	_drop()
	join_failed.emit(msg)


## The host presses Start.
func host_start() -> void:
	if mode != Mode.HOST or game.started:
		return
	var humans: Array = []
	var friend_i := 0
	for id in lobby:
		var team := 0
		if id != 1:
			team = (friend_i + 1) % 2 if versus else 0
			friend_i += 1
		humans.append({"peer": id, "hero": lobby[id].hero, "team": team, "name": lobby[id].name})
	var roster: Array = game.build_roster(humans)
	c_start.rpc(roster)
	game.begin_roster(roster, 1)


@rpc("authority", "call_remote", "reliable")
func c_start(roster: Array) -> void:
	game.begin_roster(roster, multiplayer.get_unique_id())


# ---------------------------------------------------------------------------------------------
# Finding the address friends should type
# ---------------------------------------------------------------------------------------------

func _find_addresses() -> void:
	local_ips.clear()
	for a in IP.get_local_addresses():
		if a.count(".") == 3 and not a.begins_with("127.") and not a.begins_with("169.254."):
			local_ips.append(a)
	# Ask the router to forward the port (works on most home routers; silently skipped otherwise).
	WorkerThreadPool.add_task(_try_upnp)
	var http := HTTPRequest.new()
	http.timeout = 6.0
	add_child(http)
	http.request_completed.connect(func(_r, code, _h, body):
		public_ip = body.get_string_from_utf8().strip_edges() if code == 200 else "(lookup failed: search the web for \"what is my IP\")"
		lobby_changed.emit()
		http.queue_free())
	if http.request("https://api.ipify.org") != OK:
		public_ip = "(lookup failed: search the web for \"what is my IP\")"


func _try_upnp() -> void:
	var u := UPNP.new()
	var res := u.discover(2000, 2, "")
	if res == UPNP.UPNP_RESULT_SUCCESS and u.get_gateway() and u.get_gateway().is_valid_gateway():
		var r := u.add_port_mapping(PORT, PORT, "Ironfall", "UDP", 0)
		_upnp = u
		info = "Router opened UDP port %d automatically." % PORT if r == UPNP.UPNP_RESULT_SUCCESS else "Router refused automatic port forwarding. Forward UDP %d to this PC by hand." % PORT
	else:
		info = "No UPnP router found. If friends can't connect, forward UDP port %d to this PC." % PORT
	_upnp_done = true


func _exit_tree() -> void:
	if _upnp != null and mode == Mode.HOST:
		_upnp.delete_port_mapping(PORT, "UDP")


# ---------------------------------------------------------------------------------------------
# Host: broadcasting
# ---------------------------------------------------------------------------------------------

func _process(delta: float) -> void:
	if _upnp_done:
		_upnp_done = false
		lobby_changed.emit()
	if mode != Mode.HOST or not game.started or game.over:
		return
	_snap_t -= delta
	if _snap_t <= 0.0:
		_snap_t = 1.0 / SNAP_HZ
		_send_snapshot()
	_detail_t -= delta
	if _detail_t <= 0.0 and lobby.size() > 1:
		_detail_t = 1.0 / DETAIL_HZ
		for h in game.heroes:
			c_detail.rpc(detail_of(h))


func ev(kind: String, args: Array) -> void:
	if mode == Mode.HOST and game.started and lobby.size() > 1:
		c_ev.rpc(kind, args)


func ev_to(peer: int, kind: String, args: Array) -> void:
	if mode == Mode.HOST and game.started and peer > 1:
		c_ev.rpc_id(peer, kind, args)


## Positions, health and flags for every unit, packed into 15 bytes each and cut into packets that
## fit one network frame. Structures change slowly, so they ride along every fourth snapshot.
func _send_snapshot() -> void:
	if lobby.size() < 2:
		return
	_seq += 1
	var with_structures: bool = _seq % 4 == 0
	var chunk := PackedByteArray()
	var count := 0
	for u in game.units:
		if not is_instance_valid(u) or u.net_id < 0:
			continue
		if u.kind == Unit.Kind.STRUCTURE and not with_structures:
			continue
		var fl := 0
		if u.alive:
			fl |= 1
		if u.visible_to[0]:
			fl |= 2
		if u.visible_to[1]:
			fl |= 4
		if u.kind == Unit.Kind.STRUCTURE and u.invulnerable:
			fl |= 8
		var o := chunk.size()
		chunk.resize(o + REC)
		chunk.encode_u16(o, u.net_id)
		chunk.encode_s16(o + 2, clampi(roundi(u.global_position.x * 50.0), -32767, 32767))
		chunk.encode_s16(o + 4, clampi(roundi(u.global_position.z * 50.0), -32767, 32767))
		chunk.encode_u8(o + 6, clampi(roundi(u.global_position.y * 10.0), 0, 255))
		chunk.encode_u8(o + 7, clampi(roundi(fposmod(u.facing, TAU) / TAU * 255.0), 0, 255))
		chunk.encode_u16(o + 8, clampi(roundi(u.hp), 0, 65535))
		chunk.encode_u16(o + 10, clampi(roundi(u.max_hp), 0, 65535))
		chunk.encode_u16(o + 12, clampi(roundi(u.shield), 0, 65535))
		chunk.encode_u8(o + 14, fl)
		count += 1
		if count >= PER_PACKET:
			c_snap.rpc(chunk, game.time, game.team_kills, game.wave_n)
			chunk = PackedByteArray()
			count = 0
	if count > 0:
		c_snap.rpc(chunk, game.time, game.team_kills, game.wave_n)


func detail_of(h) -> Dictionary:
	var bf := {}
	for k in h.buffs:
		bf[k] = float(h.buffs[k].get("t", 0.0))
	return {
		"id": h.net_id, "lv": h.level, "xp": h.xp, "g": h.gold, "sp": h.skill_points,
		"rk": h.ranks, "cd": h.cds, "ac": h.active_cd, "en": h.energy, "me": h.max_energy,
		"k": h.kills, "d": h.deaths, "a": h.assists, "cs": h.cs, "rs": h.respawn_t,
		"rc": h.recall_t, "rp": h.repair_t, "ad": h.ad, "ap": h.ap, "ar": h.armor,
		"as": h.attack_speed, "rg": h.attack_range, "sp2": h.move_speed, "rg2": h.hp_regen,
		"cdr": h.cdr, "ls": h.lifesteal, "er": h.energy_regen, "bn": h.bonus, "it": h.items,
		"bf": bf, "wn": game.wards.charges_of(h).n,
		"tg": h.target.net_id if h.target != null and is_instance_valid(h.target) and h.target.alive else -1,
	}


func push_detail(h) -> void:
	if mode == Mode.HOST and h.remote_peer > 1:
		c_detail.rpc_id(h.remote_peer, detail_of(h))


# ---------------------------------------------------------------------------------------------
# Client: receiving
# ---------------------------------------------------------------------------------------------

@rpc("authority", "call_remote", "unreliable_ordered", 1)
func c_snap(a: PackedByteArray, t: float, kills: Array, wave: int) -> void:
	if mode != Mode.CLIENT or not game.started:
		return
	if t >= game.time - 1.0:
		game.time = t
	game.team_kills = kills
	game.wave_n = wave
	var o := 0
	while o + REC <= a.size():
		var u = game.net_units.get(a.decode_u16(o))
		if u != null and is_instance_valid(u):
			var fl := a.decode_u8(o + 14)
			u.net_pos = Vector3(a.decode_s16(o + 2) / 50.0, a.decode_u8(o + 6) / 10.0, a.decode_s16(o + 4) / 50.0)
			u.net_face = a.decode_u8(o + 7) / 255.0 * TAU
			var hp := float(a.decode_u16(o + 8))
			if hp < u.hp - 0.5 and u.kind != Unit.Kind.STRUCTURE:
				u._flash = 0.12
			if u.kind == Unit.Kind.STRUCTURE and hp < u.hp - 0.5 and u.damage:
				u.hp = hp
				u.damage.on_hit()
				u.damage.update()
			u.hp = hp
			u.max_hp = float(a.decode_u16(o + 10))
			u.shield = float(a.decode_u16(o + 12))
			u.visible_to[0] = fl & 2 != 0
			u.visible_to[1] = fl & 4 != 0
			u.visible_to[2] = true
			if u.kind == Unit.Kind.STRUCTURE:
				u.invulnerable = fl & 8 != 0
			var alive_now := fl & 1 != 0
			if u.alive and not alive_now:
				u.net_kill()
			elif not u.alive and alive_now:
				_revive(u)
		o += REC


func _revive(u) -> void:
	if u.kind == Unit.Kind.HERO:
		u.revive(u.net_pos if u.net_pos != Vector3.INF else u.global_position)
		if u == game.player:
			game.cam.look_at_point(u.global_position)
	elif u.kind == Unit.Kind.STRUCTURE:
		game.respawn_inhib(u)


@rpc("authority", "call_remote", "reliable", 2)
func c_detail(d: Dictionary) -> void:
	if mode != Mode.CLIENT or not game.started:
		return
	var h = game.net_units.get(int(d.id))
	if h != null and is_instance_valid(h):
		h.net_apply_detail(d)
		if h == game.player and game.hud:
			game.hud.refresh()


## The swing of a replayed attack lands a moment after it starts. Units are looked up again by id
## because either one may have died in between.
func _release_later(src_id: int, tgt_id: int) -> void:
	var src = unit_of(src_id)
	var t = unit_of(tgt_id)
	if src != null and t != null and src.alive and t.alive:
		src._release_attack(t)


@rpc("authority", "call_remote", "reliable")
func c_ev(kind: String, args: Array) -> void:
	if mode != Mode.CLIENT or not game.started:
		return
	match kind:
		"spawn_minion":
			game.make_minion(args[1], args[2], args[3], args[4], args[5], args[0])
		"camp_fill":
			game.fill_camp(game.camps[args[0]], args[1])
		"atk":
			var src = unit_of(args[0])
			var t = unit_of(args[1])
			if src == null:
				return
			src.target = t
			src._net_atk = 0.4
			src._play_attack()
			if t != null:
				var wt: float = src.windup_frac / maxf(src.attack_speed, 0.2)
				get_tree().create_timer(wt).timeout.connect(_release_later.bind(args[0], args[1]))
		"fire":
			var s = unit_of(args[0])
			var t2 = unit_of(args[1])
			if s != null and t2 != null:
				s.target = t2
				s._fire(t2)
		"cast":
			var h = unit_of(args[0])
			if h != null:
				h.cast_visual(args[1], args[2], unit_of(args[3]))
		"recall":
			var rh = unit_of(args[0])
			if rh != null:
				if args[1]:
					rh.recall_t = 0.0
					game.fx.recall_start(rh)
				else:
					rh.recall_t = -1.0
					game.fx.recall_cancel(rh)
		"recall_done":
			var dh = unit_of(args[0])
			if dh != null:
				dh.recall_t = -1.0
				game.finish_recall(dh)
		"died":
			var du = unit_of(args[0])
			if du != null:
				du.net_kill()
		"level":
			var lh = unit_of(args[0])
			if lh != null:
				game.fx.level_up(lh)
				if lh == game.player:
					game.hud.on_player_level()
		"say":
			game.hud.announce(args[0])
		"voice":
			if game.get("sfx") and game.sfx:
				game.sfx.voice(str(args[0]))
		"say2":
			var txt: String = args[1] if args[0] == game.player.team else args[2]
			if txt != "":
				game.hud.announce(txt)
		"feed":
			var killer = unit_of(args[0])
			var victim = unit_of(args[1])
			if victim != null:
				game.hud.kill_feed(killer, victim, args[2])
		"scrap":
			game.fx.scrap_pop(args[0], args[1], args[2])
			game.sfx.ui("coins", -15.0, 1.2)
		"text":
			game.fx.float_text(args[0], args[1], args[2], args[3])
		"ward":
			var wh = unit_of(args[0])
			if wh != null:
				game.wards.wards.append(game.wards._build(wh.team, args[1], wh))
		"pickup":
			var ph = unit_of(args[1])
			if ph != null and args[0] < game.pickups.cubes.size():
				game.pickups._take(game.pickups.cubes[args[0]], ph)
		"toast":
			game.hud.toast(args[0])
		"gate":
			if game.gates:
				game.gates.apply_net(args[0])
		"over":
			game.net_game_over(args[0])


# ---------------------------------------------------------------------------------------------
# Friend -> host: commands
# ---------------------------------------------------------------------------------------------

func send_cmd(kind: String, args: Array) -> void:
	if mode == Mode.CLIENT:
		s_cmd.rpc_id(1, kind, args)


@rpc("any_peer", "call_remote", "reliable")
func s_cmd(kind: String, args: Array) -> void:
	if mode != Mode.HOST or not game.started or game.over:
		return
	var id := multiplayer.get_remote_sender_id()
	var h = null
	for x in game.heroes:
		if x.remote_peer == id:
			h = x
	if h == null or not h.alive and kind != "rank" and kind != "buy" and kind != "sell":
		return
	match kind:
		"move":
			h.ignored = null
			h.attack_move = false
			h.order_move(args[0])
		"amove":
			h.ignored = null
			h.order_move(args[0])
			h.attack_move = true
		"attack":
			var u = unit_of(args[0])
			if u != null and h.is_enemy(u) and u.targetable():
				h.order_attack(u)
		"stop":
			h.stop()
		"ignore":
			var iu = unit_of(args[0])
			if iu != null and iu.kind != Unit.Kind.STRUCTURE:
				h.ignored = iu
				if h.target == iu:
					h.stop()
		"cast":
			h.cast(args[0], args[1], unit_of(args[2]))
		"rank":
			h.rank_up(args[0])
		"buy":
			h.buy(args[0])
		"sell":
			h.sell(args[0])
		"use":
			h.use_consumable(args[0])
		"active":
			h.use_active(args[0])
		"recall":
			h.start_recall()
		"ward":
			if game.wards.place(h, args[0]):
				ev("ward", [h.net_id, game.wards.wards[game.wards.wards.size() - 1].node.global_position])
		"wardhit":
			game.wards.strike_near(h)
	push_detail(h)
