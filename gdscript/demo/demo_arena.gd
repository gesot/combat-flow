extends Node2D
# Sparks, sounds and screen shake for every hit, plus the on-screen switches
# that turn parts of the addon off so you can feel what each one adds.

const Effects := preload("demo_effects.gd")

var _buffer_time := 0.0
var _shake := 0.0

@onready var _camera: Camera2D = $Camera
@onready var _sounds: Node = $Sounds
@onready var _player_combo: CombatComboController = $Player/Combo


func _ready() -> void:
	_buffer_time = _player_combo.buffer_time

	var knockbacks: Array[CombatKnockback] = []
	for node in find_children("*", "", true, false):
		if node is CombatHitbox:
			node.hit_landed.connect(_on_hit_landed)
		elif node is CombatKnockback:
			knockbacks.append(node)

	%Hitstop.toggled.connect(func(on: bool) -> void: CombatHitstop.enabled = on)
	%Knockback.toggled.connect(func(on: bool) -> void:
		for knockback in knockbacks:
			knockback.resistance = 0.0 if on else 1.0)
	%Buffer.toggled.connect(func(on: bool) -> void: _player_combo.buffer_time = _buffer_time if on else 0.0)
	%Enemy.toggled.connect(func(on: bool) -> void: $Enemy.aggressive = on)


# Hitstop is global, so do not leave it off for whatever runs next.
func _exit_tree() -> void:
	CombatHitstop.enabled = true


func _unhandled_input(event: InputEvent) -> void:
	for button: CheckButton in [%Hitstop, %Knockback, %Buffer, %Enemy]:
		if event.is_action_pressed("toggle_" + button.name.to_lower()):
			button.button_pressed = not button.button_pressed


func _process(delta: float) -> void:
	_shake = move_toward(_shake, 0.0, 40.0 * delta)
	_camera.offset = Vector2(randf_range(-1, 1), randf_range(-1, 1)) * _shake


func _on_hit_landed(hit: CombatHit) -> void:
	var heavy := hit.attack.damage > 1
	Effects.spark(self, hit.position, heavy)
	_sounds.play("heavy" if heavy else "hit")
	_shake = maxf(_shake, 9.0 if heavy else 2.5)
