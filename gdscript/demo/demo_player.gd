extends CharacterBody2D
# An ordinary character script that uses the addon. This is the file to read
# when adding Combat Flow to your own character: the parts that matter are
# marked with "Combat Flow". The attack button is set in the inspector, in the
# Combo node's Input Action.

@export var speed := 300.0
@export var jump_velocity := -640.0
@export var gravity := 1500.0

var _spawn := Vector2.ZERO
var _facing := 1

@onready var _sprite: AnimatedSprite2D = $Sprite
@onready var _health: CombatHealth = $Health
@onready var _combo: CombatComboController = $Combo
@onready var _knockback: CombatKnockback = $Knockback
@onready var _sounds: Node = $Sounds


func _ready() -> void:
	_spawn = position

	# Combat Flow: react to what happens.
	_combo.attack_started.connect(_on_attack_started)
	_health.damaged.connect(func(_hit: CombatHit) -> void: _sounds.play("hurt"))
	_health.died.connect(_on_died)
	# Flinch again when hit during a stun.
	_knockback.stun_started.connect(func(_seconds: float) -> void: _sprite.play("hurt"))


func _physics_process(delta: float) -> void:
	velocity.y += gravity * delta

	# Combat Flow: skip input while stunned, so knockback can play out.
	var can_act := not _knockback.is_stunned and not _health.is_dead
	var direction := Input.get_axis("move_left", "move_right") if can_act else 0.0

	if can_act:
		if Input.is_action_just_pressed("jump") and is_on_floor() and not _combo.is_attacking:
			velocity.y = jump_velocity
			_sounds.play("jump")
		if direction != 0.0 and not _combo.is_attacking:
			_face(direction)

	# Attacks slow you down on the ground, but not in the air.
	if _combo.is_attacking and is_on_floor():
		direction = 0.0
	# Turn around almost at once, instead of sliding backwards.
	if can_act and direction * velocity.x < 0.0:
		velocity.x = 0.0
	velocity.x = move_toward(velocity.x, direction * speed, (2200.0 if can_act else 500.0) * delta)

	move_and_slide()
	_update_animation(direction)


func _on_attack_started(attack: CombatAttack) -> void:
	var heavy := attack.damage > 1

	# Allow turning between combo hits, and step into each swing.
	var direction := Input.get_axis("move_left", "move_right")
	if direction != 0.0:
		_face(direction)
	if is_on_floor():
		velocity.x = _facing * (260.0 if heavy else 130.0)
	_sounds.play("swing", 0.9 if heavy else 1.0)


func _face(direction: float) -> void:
	_facing = -1 if direction < 0.0 else 1
	# Combat Flow: the hitbox follows, because its flip_with is this sprite.
	_sprite.flip_h = _facing < 0


func _update_animation(direction: float) -> void:
	# Blink while invulnerable after being hurt.
	var blink := not _health.is_dead and _health.is_invulnerable and Time.get_ticks_msec() / 70 % 2 == 0
	_sprite.self_modulate.a = 0.35 if blink else 1.0

	# Combat Flow: the combo owns the animation during an attack.
	if _combo.is_attacking:
		return
	if _health.is_dead:
		_animate("death")
	elif _knockback.is_stunned:
		_animate("hurt")
	elif not is_on_floor():
		_animate("jump" if velocity.y < 0.0 else "fall")
	else:
		_animate("run" if direction != 0.0 else "idle")


# play would restart a finished animation, so the character would die or flinch twice.
func _animate(animation: String) -> void:
	if _sprite.animation != animation:
		_sprite.play(animation)


func _on_died(_hit: CombatHit) -> void:
	_combo.cancel()
	await get_tree().create_timer(1.5).timeout
	if not is_inside_tree():
		return
	position = _spawn
	velocity = Vector2.ZERO
	_health.revive()
