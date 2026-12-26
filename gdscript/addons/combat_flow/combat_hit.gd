class_name CombatHit
extends RefCounted
## What one hit carries. Passed to every hit signal.

enum Result {
	LANDED, ## The hit connected.
	BLOCKED, ## The target was invulnerable.
	IGNORED, ## The target was dead or on the same team.
}

## May be null for a hit you made yourself. Such a hit does not stun.
var attack: CombatAttack

## Final damage, after the hurtbox's multiplier.
var damage := 0

## Who dealt the hit. May have been freed if you keep the hit around.
var attacker: Node

var target: CombatHurtbox

## Roughly where the hit connected, for sparks and sounds.
var position := Vector2.ZERO

## Velocity to give the target, already pointing the right way.
var knockback := Vector2.ZERO

var team := 0


## Turns an attack's knockback into a world-space velocity. The fallback direction
## is used when attacker and target are at the same spot.
static func resolve_knockback(from_attack: CombatAttack, from: Vector2, to: Vector2, fallback_direction: Vector2) -> Vector2:
	const TOO_CLOSE := 0.01
	var away := to - from

	if from_attack.knockback_mode == CombatAttack.KnockbackMode.RADIAL:
		if away.length() < TOO_CLOSE:
			away = fallback_direction
		if away.length() < TOO_CLOSE:
			away = Vector2.RIGHT
		return away.normalized() * from_attack.knockback.length()

	var x := away.x if absf(away.x) >= TOO_CLOSE else fallback_direction.x
	return Vector2(-from_attack.knockback.x if x < 0.0 else from_attack.knockback.x, from_attack.knockback.y)
