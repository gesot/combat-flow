class_name CombatKnockback
extends Node
## Optional. Pushes and stuns a character when it is hit. It only sets the body's
## velocity; your script still moves the body and should skip input while is_stunned.

signal stun_started(seconds: float)
signal stun_ended

const Util := preload("combat_util.gd")

## Defaults to the parent.
@export var body: CharacterBody2D

## When empty, every hurtbox under body is used.
@export var hurtbox: CombatHurtbox

## Optional. Its attack is cancelled when a hit stuns this character.
@export var combo_controller: CombatComboController

## Reduces knockback and stun. 1 ignores both.
@export_range(0, 1, 0.05) var resistance := 0.0

## Read only.
var is_stunned: bool:
	get:
		return _stun_left > 0.0

var _stun_left := 0.0


func _ready() -> void:
	if not body:
		body = get_parent() as CharacterBody2D
	if not body:
		Util.warn(self, "Needs a CharacterBody2D as its parent or in body.")
		return
	Util.connect_hurt(self, hurtbox, body, _on_hurt)


func _physics_process(delta: float) -> void:
	if _stun_left <= 0.0:
		return
	_stun_left -= delta
	if _stun_left <= 0.0:
		stun_ended.emit()


func _on_hurt(hit: CombatHit) -> void:
	var amount := 1.0 - clampf(resistance, 0.0, 1.0)
	var knockback := hit.knockback * amount
	if is_instance_valid(body) and not knockback.is_zero_approx():
		body.velocity = knockback

	var stun := hit.attack.hitstun * amount if hit.attack else 0.0
	if stun <= 0.0:
		return
	_stun_left = maxf(_stun_left, stun)
	if is_instance_valid(combo_controller):
		combo_controller.cancel()
	stun_started.emit(_stun_left)
