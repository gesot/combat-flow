class_name CombatHurtbox
extends Area2D
## The area that can be hit. Works without a CombatHealth, for targets that only react.

## A hit landed here. Fires after health is updated.
signal hurt(hit: CombatHit)

const Util := preload("combat_util.gd")

## Optional. Found automatically when left empty.
@export var health: CombatHealth

## The same non-zero team cannot hurt itself. 0 hits and is hit by everyone.
@export var team := 0

## Blocks every hit while on. Useful for dodges.
@export var invulnerable := false

@export_range(0, 5, 0.05, "or_greater") var damage_multiplier := 1.0


func _ready() -> void:
	_resolve_health()


## The thing being hit: the health node's parent, or this hurtbox's parent.
func get_entity() -> Node:
	var found := _resolve_health()
	var entity := found.get_parent() if found else get_parent()
	return entity if entity else self


## Delivers a hit. Hitboxes call this; you can too, for example from a raycast.
func receive_hit(hit: CombatHit) -> CombatHit.Result:
	var found := _resolve_health()
	if (team != 0 and team == hit.team) or (found and found.is_dead):
		return CombatHit.Result.IGNORED
	if invulnerable:
		return CombatHit.Result.BLOCKED

	hit.target = self
	hit.damage = maxi(0, roundi(hit.damage * damage_multiplier))

	var result := found.apply_hit(hit) if found else CombatHit.Result.LANDED
	if result == CombatHit.Result.LANDED:
		hurt.emit(hit)
	return result


func _resolve_health() -> CombatHealth:
	if is_instance_valid(health):
		return health

	# Look beside this node, then further up, so a hurtbox nested under a
	# flipped visual still finds it. Never look outside the character.
	health = null
	var node := get_parent()
	while node:
		health = Util.find(node, CombatHealth)
		if health or node is PhysicsBody2D or node == owner:
			break
		node = node.get_parent()
	return health
