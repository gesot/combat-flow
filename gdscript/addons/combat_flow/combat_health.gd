class_name CombatHealth
extends Node
## Hit points. Add as a child of anything that can be damaged. Never frees its owner.

signal health_changed(current: int, maximum: int)

## A hit removed HP.
signal damaged(hit: CombatHit)

## HP reached 0. Fires once until [method revive].
signal died(hit: CombatHit)

const Util := preload("combat_util.gd")

## Lowering this at runtime also lowers current HP. Raising it does not heal.
@export_range(1, 100, 1, "or_greater") var max_health := 5:
	set(value):
		max_health = maxi(1, value)
		if not is_node_ready():
			return
		current = mini(current, max_health)
		health_changed.emit(current, max_health)

## Seconds of invulnerability after taking damage.
@export_range(0, 3, 0.05, "or_greater", "suffix:s") var invulnerability_time := 0.0

## HP right now. Read only: use [method apply_hit], [method heal] and [method revive].
var current := 0

## Read only.
var is_dead := false

## Read only.
var is_invulnerable: bool:
	get:
		return _invulnerable_left > 0.0

var _invulnerable_left := 0.0
var _overlaps_stale_until := -1


func _ready() -> void:
	current = max_health


func _physics_process(delta: float) -> void:
	if _invulnerable_left > 0.0:
		_invulnerable_left -= delta


func apply_hit(hit: CombatHit) -> CombatHit.Result:
	if is_dead:
		return CombatHit.Result.IGNORED
	if is_invulnerable:
		return CombatHit.Result.BLOCKED

	var damage := maxi(0, hit.damage)
	if damage == 0:
		return CombatHit.Result.LANDED

	current = maxi(0, current - damage)
	is_dead = current == 0
	_invulnerable_left = invulnerability_time

	health_changed.emit(current, max_health)
	damaged.emit(hit)
	# A handler above may have revived us.
	if is_dead:
		died.emit(hit)
	return CombatHit.Result.LANDED


## Restores HP up to max_health. Does nothing while dead; use [method revive].
func heal(amount: int) -> void:
	if is_dead or amount <= 0 or current == max_health:
		return
	current += mini(amount, max_health - current)
	health_changed.emit(current, max_health)


## Brings the target back with the given HP. 0 or less means full HP.
func revive(amount := 0) -> void:
	is_dead = false
	_overlaps_stale_until = Util.stale_until()
	_invulnerable_left = 0.0
	current = max_health if amount <= 0 else mini(amount, max_health)
	health_changed.emit(current, max_health)


# Right after revive, overlaps still describe where the target was before it
# respawned, so hitboxes wait.
func _just_revived() -> bool:
	return _overlaps_stale_until >= Engine.get_physics_frames()
