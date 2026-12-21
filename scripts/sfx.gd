extends Node
## Sound manager. One-shots are grouped by name (assets/audio/sfx/<group>_<n>.ogg, a random
## variant per play). World sounds are positioned relative to the camera's ground focus and
## faded by distance, so things near the middle of the screen are loud and off-screen fighting
## is a murmur. Also runs the music and city ambience loops, and engine loops for tracked and
## hover platforms. Buses: Master > Music / Effects / Ambience.

const SFX_DIR := "res://assets/audio/sfx/"
## Playlist: the two Duel on the Rim tracks, played back to back on a loop (V1, V2, V1, ...).
const TRACKS := [
	"res://assets/audio/music/duel_on_the_rim_v1.ogg",
	"res://assets/audio/music/duel_on_the_rim_v2.ogg",
]
const AMBIENCE := "res://assets/audio/music/ambience_city.ogg"
const VOICES := 40
const NEAR := 14.0       # full volume inside this ground distance from the camera focus
const FAR := 70.0        # silent beyond this

var game: Node
var bank := {}           # group -> Array[AudioStream]
var _pool: Array[AudioStreamPlayer] = []
var _next := 0
var _recent := {}        # group -> Array of play times (rate limit)
var _clock := 0.0
var music: AudioStreamPlayer
var _order: Array = []
var _track_i := 0
var ambience: AudioStreamPlayer
var _loops := {}         # "<owner id>:<tag>" -> {p, base, level, owner}
var _panner: Array = []  # per-voice panner effect
var announcer: AudioStreamPlayer
const VOICE_DIR := "res://assets/audio/voice/"


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for b in ["Music", "Effects", "Ambience"]:
		if AudioServer.get_bus_index(b) < 0:
			AudioServer.add_bus()
			var i := AudioServer.bus_count - 1
			AudioServer.set_bus_name(i, b)
			AudioServer.set_bus_send(i, "Master")
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Music"), -6.0)
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Ambience"), -10.0)
	# Glue + safety: gentle compression on effects, a hard limiter on the master.
	var fx_bus := AudioServer.get_bus_index("Effects")
	if AudioServer.get_bus_effect_count(fx_bus) == 0:
		var comp := AudioEffectCompressor.new()
		comp.threshold = -14.0
		comp.ratio = 3.0
		comp.attack_us = 2000.0
		comp.release_ms = 180.0
		AudioServer.add_bus_effect(fx_bus, comp)
	if AudioServer.get_bus_effect_count(0) == 0:
		var lim := AudioEffectHardLimiter.new()
		lim.ceiling_db = -1.0
		lim.pre_gain_db = 5.0
		AudioServer.add_bus_effect(0, lim)
	_load_bank()
	print("sfx: %d sound groups, %d clips" % [bank.size(), bank.values().reduce(func(a, l): return a + l.size(), 0)])
	# Each voice gets its own little bus with a panner, so world sounds sit left/right on screen.
	for i in VOICES:
		var bus := "SfxVoice%d" % i
		var bi := AudioServer.get_bus_index(bus)
		if bi < 0:
			AudioServer.add_bus()
			bi = AudioServer.bus_count - 1
			AudioServer.set_bus_name(bi, bus)
			AudioServer.set_bus_send(bi, "Effects")
			AudioServer.add_bus_effect(bi, AudioEffectPanner.new())
		_panner.append(AudioServer.get_bus_effect(bi, 0))
		var p := AudioStreamPlayer.new()
		p.bus = bus
		add_child(p)
		_pool.append(p)
	music = AudioStreamPlayer.new()
	music.bus = "Music"
	add_child(music)
	music.finished.connect(_next_track)
	_order = range(TRACKS.size())
	music.stream = load(TRACKS[_order[0]])
	ambience = AudioStreamPlayer.new()
	ambience.bus = "Ambience"
	ambience.stream = _looped(load(AMBIENCE))
	add_child(ambience)
	announcer = AudioStreamPlayer.new()
	announcer.bus = "Master"
	announcer.volume_db = -6.0
	add_child(announcer)
	get_tree().node_added.connect(_on_node_added)


func _load_bank() -> void:
	var d := DirAccess.open(SFX_DIR)
	if d == null:
		push_warning("sfx: no sound folder")
		return
	for f in d.get_files():
		f = f.trim_suffix(".import").trim_suffix(".remap")
		if not f.ends_with(".ogg"):
			continue
		var base := f.get_basename()
		var group := base
		var us := base.rfind("_")
		if us > 0 and base.substr(us + 1).is_valid_int():
			group = base.substr(0, us)
		if not bank.has(group):
			bank[group] = []
		var s = load(SFX_DIR + f)
		if s and s not in bank[group]:
			bank[group].append(s)


func _looped(s: AudioStream) -> AudioStream:
	if s is AudioStreamOggVorbis:
		s.loop = true
	return s


func _next_track() -> void:
	_track_i = (_track_i + 1) % _order.size()
	music.stream = load(TRACKS[_order[_track_i]])
	music.play()


func start_music() -> void:
	if not music.playing:
		music.play()
	if not ambience.playing:
		ambience.play()


# --------------------------------------------------------------------------------------------
# One-shots
# --------------------------------------------------------------------------------------------

## Interface / non-positional sound.
func voice(id: String) -> void:
	var path := VOICE_DIR + id + ".ogg"
	if announcer == null or not ResourceLoader.exists(path):
		return
	announcer.stream = load(path)
	announcer.play()


func ui(group: String, vol_db: float = 0.0, pitch: float = 1.0) -> void:
	_play(group, vol_db, pitch, 0.0, 0.04)


## World sound at a position. Quietly dropped when far from the camera.
func at(group: String, pos: Vector3, vol_db: float = 0.0, pitch: float = 1.0, pitch_var: float = 0.07) -> void:
	if game == null or game.cam == null:
		return
	var focus: Vector3 = game.cam.focus
	var d := Vector2(pos.x - focus.x, pos.z - focus.z).length()
	if d >= FAR:
		return
	var att := 1.0 - clampf((d - NEAR) / (FAR - NEAR), 0.0, 1.0)
	# Pan from where it is on screen.
	var pan := 0.0
	var cam: Camera3D = game.cam.camera
	if cam and cam.is_inside_tree():
		var vp := cam.get_viewport().get_visible_rect().size
		var sp := cam.unproject_position(pos)
		pan = clampf((sp.x / maxf(vp.x, 1.0) - 0.5) * 1.4, -0.85, 0.85)
	_play(group, vol_db + linear_to_db(maxf(att * att, 0.001)), pitch, pan, pitch_var)


func _play(group: String, vol_db: float, pitch: float, pan: float, pitch_var: float) -> void:
	var list: Array = bank.get(group, [])
	if list.is_empty() or vol_db < -45.0:
		return
	# Rate limit: at most 3 of the same group per 70 ms (minion waves would otherwise roar).
	var r: Array = _recent.get(group, [])
	while r.size() > 0 and _clock - r[0] > 0.07:
		r.pop_front()
	if r.size() >= 3:
		return
	r.append(_clock)
	_recent[group] = r
	# Take a free voice, or steal the oldest.
	var idx := -1
	for k in VOICES:
		var i := (_next + k) % VOICES
		if not _pool[i].playing:
			idx = i
			break
	if idx < 0:
		idx = _next
	_next = (idx + 1) % VOICES
	var p := _pool[idx]
	p.stream = list[randi() % list.size()]
	p.volume_db = vol_db
	p.pitch_scale = maxf(0.2, pitch * (1.0 + randf_range(-pitch_var, pitch_var)))
	_panner[idx].pan = pan
	p.play()


# --------------------------------------------------------------------------------------------
# Loops attached to units (tracked / hover engines, recall hum)
# --------------------------------------------------------------------------------------------

func attach_loop(owner: Node3D, group: String, base_db: float, tag: String = "engine") -> void:
	var key := "%d:%s" % [owner.get_instance_id(), tag]
	if _loops.has(key) or not bank.has(group):
		return
	var p := AudioStreamPlayer.new()
	p.bus = "Effects"
	p.stream = _looped(bank[group][0].duplicate())
	p.volume_db = -80.0
	add_child(p)
	p.play()
	_loops[key] = {"p": p, "base": base_db, "level": 0.0, "owner": owner}


func set_loop_level(owner: Node3D, level: float, tag: String = "engine") -> void:
	var key := "%d:%s" % [owner.get_instance_id(), tag]
	if _loops.has(key):
		_loops[key].level = level


func detach_loop(owner: Node3D, tag: String = "engine") -> void:
	var key := "%d:%s" % [owner.get_instance_id(), tag]
	if _loops.has(key):
		_loops[key].p.queue_free()
		_loops.erase(key)


func _process(delta: float) -> void:
	_clock += delta
	if game == null or game.cam == null:
		return
	var focus: Vector3 = game.cam.focus
	for key in _loops.keys():
		var L: Dictionary = _loops[key]
		var owner = L.owner
		if not is_instance_valid(owner):
			L.p.queue_free()
			_loops.erase(key)
			continue
		var pos: Vector3 = owner.global_position
		var d := Vector2(pos.x - focus.x, pos.z - focus.z).length()
		var att := 1.0 - clampf((d - NEAR) / (FAR * 0.6 - NEAR), 0.0, 1.0)
		var vis: bool = owner.visible and (owner.get("alive") != false)
		var target: float = (L.base + linear_to_db(maxf(att * att * L.level, 0.0005))) if vis else -80.0
		L.p.volume_db = lerpf(L.p.volume_db, target, minf(1.0, delta * 6.0))
		L.p.pitch_scale = lerpf(L.p.pitch_scale, 0.85 + 0.3 * L.level, minf(1.0, delta * 3.0))


func _exit_tree() -> void:
	# Stop everything so no playbacks are left alive at quit.
	for p in _pool:
		p.stop()
		p.stream = null
	for k in _loops:
		_loops[k].p.stop()
	if music:
		music.stop()
	if ambience:
		ambience.stop()
	if announcer:
		announcer.stop()
		announcer.stream = null
	bank.clear()


# --------------------------------------------------------------------------------------------
# Every button in the game clicks.
# --------------------------------------------------------------------------------------------

func _on_node_added(n: Node) -> void:
	if n is BaseButton and not n.has_meta("silent"):
		(n as BaseButton).pressed.connect(func(): ui("ui_click", -6.0))
		(n as BaseButton).mouse_entered.connect(func(): if not (n as BaseButton).disabled: ui("ui_tick", -20.0))
	elif n is Slider:
		(n as Slider).drag_ended.connect(func(_c): ui("ui_tick", -8.0))
