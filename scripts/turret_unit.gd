extends "res://scripts/unit.gd"
## A deployed steam turret as a real unit: it has health and armour, enemy minions, towers, heroes
## and area abilities can target and destroy it. Tinker's firing logic lives in main.deploy_turret();
## this class owns the body (hp, death, expiry) and carries the visual model.

var owner_hero = null
var big := false
var lane := "none"          # minion-shaped fields other systems read
var mtype := "turret"
var turret_model: Node3D


func setup_turret(t: int, is_big: bool, hp_v: float, armor_v: float, g: Node, who) -> void:
	team = t
	kind = Kind.MINION
	display_name = "Big Bertha" if is_big else "Steam Turret"
	owner_hero = who
	big = is_big
	max_hp = hp_v
	armor = armor_v
	radius = 1.5 if is_big else 0.9
	height = 3.0 if is_big else 2.0
	sight = 9.0
	gold_value = 40 if is_big else 20
	xp_value = 0
	melee = false
	attack_range = 0.0
	setup(g)


## Turrets never move or path; they only run status effects (stun, flash).
func tick(delta: float) -> void:
	if not alive:
		return
	_tick_status(delta)


func puppet_tick(_delta: float) -> void:
	pass


## Destroyed by the enemy: blow up with the usual steam-and-sparks and clean up.
func die(killer) -> void:
	if not alive:
		return
	super.die(killer)
	if not alive:
		_remove(true)


## Ran out of steam (or replaced by a newer turret).
func expire() -> void:
	if not alive:
		return
	alive = false
	game.units.erase(self)
	_remove(true)


func _remove(with_fx: bool) -> void:
	if with_fx and is_instance_valid(turret_model) and game.get("fx"):
		game.fx.turret_expire(turret_model)
	game.units.erase(self)
	queue_free()
