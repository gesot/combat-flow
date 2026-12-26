class_name CombatAttack
extends Resource
## One attack, edited in the inspector.

enum KnockbackMode {
	SIDE_VIEW, ## X pushes away from the attacker, Y is used as written.
	RADIAL, ## Pushes directly away from the attacker, using the vector's length.
}

## Animation to play. Not needed for attacks used only by a hitbox, such as spikes.
@export var animation: StringName = &""

@export_group("Timing (frames)")

## First frame that deals damage.
@export var active_start := 0

## Last frame that deals damage.
@export var active_end := 0

## First frame where a buffered press may start the next attack. -1 waits for the animation to end.
@export var chain_from := -1

@export_group("Hit")

## Optional. Name of the collision shape under the hitbox that this attack uses, for
## attacks that reach further than others. When empty, the shapes are used as set in the scene.
@export var hitbox_shape: StringName = &""

@export var damage := 1

## Speed given to the target. Negative Y is up. Needs a CombatKnockback node on the target.
@export var knockback := Vector2.ZERO

@export var knockback_mode := KnockbackMode.SIDE_VIEW

## Seconds the target is stunned. Needs a CombatKnockback node on the target.
@export_range(0, 2, 0.01, "or_greater", "suffix:s") var hitstun := 0.0

## Seconds the whole game slows down when this attack lands.
@export_range(0, 0.5, 0.01, "or_greater", "suffix:s") var hitstop := 0.0
