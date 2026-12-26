extends StaticBody2D
# The training dummy and the crates: only health and a hurtbox are needed.

const Effects := preload("demo_effects.gd")

@export var respawn_time := 1.5
@export var wobble := false
@export var debris_color := Color("ce9c68")

var _wobble_tween: Tween

@onready var _visual: Node2D = $Visual
@onready var _health: CombatHealth = $Health
@onready var _shape: CollisionShape2D = $Shape


func _ready() -> void:
	$Hurtbox.hurt.connect(_on_hurt)
	_health.died.connect(_on_died)


func _on_hurt(hit: CombatHit) -> void:
	if not wobble:
		return
	if _wobble_tween:
		_wobble_tween.kill()
	_wobble_tween = create_tween()
	_visual.rotation = signf(hit.knockback.x) * (0.6 if hit.damage > 1 else 0.25)
	_wobble_tween.tween_property(_visual, "rotation", 0.0, 0.7).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)


func _on_died(hit: CombatHit) -> void:
	$Sounds.play("break")
	visible = false
	_shape.set_deferred("disabled", true)
	Effects.debris(get_parent(), $Hurtbox/Shape.global_position, hit.knockback, debris_color)

	# Come back once nobody is standing here.
	await get_tree().create_timer(respawn_time).timeout
	while is_inside_tree() and _is_occupied():
		await get_tree().create_timer(respawn_time).timeout
	if not is_inside_tree():
		return
	visible = true
	_shape.disabled = false
	_health.revive()


func _is_occupied() -> bool:
	return get_tree().get_nodes_in_group("character").any(func(character: Node2D) -> bool:
		return character.global_position.distance_to(global_position) < 70.0)
