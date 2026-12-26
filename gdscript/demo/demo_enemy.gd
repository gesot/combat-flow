extends CharacterBody2D
# Walks to the player and swings. Uses the same addon nodes as the player.

@export var target: Node2D
@export var speed := 105.0
@export var sight_range := 400.0
@export var attack_range := 92.0
@export var attack_pause := 1.1

## When off, he stands still and can be used as a second training dummy.
var aggressive := true:
	set(value):
		aggressive = value
		if not value:
			_combo.cancel()

var _spawn := Vector2.ZERO
var _pause := 0.0

@onready var _sprite: AnimatedSprite2D = $Sprite
@onready var _health: CombatHealth = $Health
@onready var _combo: CombatComboController = $Combo
@onready var _knockback: CombatKnockback = $Knockback


func _ready() -> void:
	_spawn = position
	_combo.attack_started.connect(func(_attack: CombatAttack) -> void: _pause = attack_pause)
	_combo.attack_finished.connect(func(_attack: CombatAttack, _interrupted: bool) -> void: _pause = attack_pause)
	_health.died.connect(_on_died)
	# Flinch again when hit during a stun.
	_knockback.stun_started.connect(func(_seconds: float) -> void: _sprite.play("hurt"))


func _physics_process(delta: float) -> void:
	velocity.y += 1500.0 * delta
	_pause -= delta

	var can_act := not _knockback.is_stunned and not _health.is_dead
	var move := 0.0
	if aggressive and can_act and not _combo.is_attacking and target and not _is_target_dead():
		var gap := target.global_position - global_position
		if gap.length() < sight_range:
			_sprite.flip_h = gap.x < 0.0
			if absf(gap.x) > attack_range:
				move = signf(gap.x)
			elif _pause <= 0.0 and absf(gap.y) < 60.0:
				_combo.request_attack()

	velocity.x = move_toward(velocity.x, move * speed, (1400.0 if can_act else 500.0) * delta)
	move_and_slide()

	if not _combo.is_attacking:
		if _health.is_dead:
			_animate("death")
		elif not can_act:
			_animate("hurt")
		else:
			_animate("run" if move != 0.0 else "idle")


func _is_target_dead() -> bool:
	var health: CombatHealth = target.get_node_or_null("Health")
	return health != null and health.is_dead


# play would restart a finished animation, so the character would die or flinch twice.
func _animate(animation: String) -> void:
	if _sprite.animation != animation:
		_sprite.play(animation)


func _on_died(_hit: CombatHit) -> void:
	_combo.cancel()
	var tween := create_tween()
	tween.tween_interval(0.9)
	tween.tween_property(self, "modulate:a", 0.0, 0.4)
	tween.tween_interval(0.6)
	await tween.finished
	position = _spawn
	velocity = Vector2.ZERO
	modulate = Color.WHITE
	_health.revive()
