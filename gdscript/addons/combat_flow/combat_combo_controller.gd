class_name CombatComboController
extends Node
## Plays attacks in order, remembers early button presses, and opens the hitbox
## on the right animation frames. Set input_action, or call [method request_attack] when the attack
## button is pressed, and leave the animation alone while is_attacking is true.

signal attack_started(attack: CombatAttack)

## Interrupted is true for [method cancel], [method play_attack], or an animation changed by other code.
## Chaining into the next attack is not an interruption.
signal attack_finished(attack: CombatAttack, interrupted: bool)

## The next press starts from the first attack again.
signal combo_ended

const Util := preload("combat_util.gd")

## The combo, in order. One entry for each hit.
@export var attacks: Array[CombatAttack] = []

@export var hitbox: CombatHitbox

## Set this or player. Sprite is used if both are set.
@export var sprite: AnimatedSprite2D

@export var player: AnimationPlayer

## Optional. The Input Map action that attacks, so no script has to call [method request_attack].
## Ignored while a CombatKnockback next to this node is stunned or a CombatHealth is dead.
@export_custom(PROPERTY_HINT_INPUT_NAME, "loose_mode") var input_action: StringName = &""

## Frames per second used to read attack frame numbers from an AnimationPlayer.
@export_range(1, 120, 1) var player_fps := 12.0

## How long an early press is remembered.
@export_range(0, 1, 0.01, "or_greater", "suffix:s") var buffer_time := 0.25

## How long after an attack ends the next press still continues the combo.
@export_range(0, 2, 0.01, "or_greater", "suffix:s") var combo_reset_time := 0.15

## Lets the last attack chain straight back into the first.
@export var loop_combo := false

## Read only.
var is_attacking: bool:
	get:
		return current_attack != null

## Read only.
var current_attack: CombatAttack

## Position of the latest combo attack, or -1 outside a combo. Read only.
var combo_index := -1

var _buffer_left := 0.0
var _reset_left := 0.0
var _frame := 0
var _player_time := 0.0
var _animation_ended := false
var _window_opened := false
var _warned_loop := false


func _ready() -> void:
	if not sprite and not player:
		Util.warn(self, "Assign sprite or player, or attacks cannot play.")
	if not hitbox:
		Util.warn(self, "hitbox is not assigned, so attacks will not deal damage.")
	if attacks.is_empty():
		Util.warn(self, "attacks is empty.")
	if input_action and not InputMap.has_action(input_action):
		Util.warn(self, "There is no '%s' action. Add it in Project Settings > Input Map." % input_action)


# Unhandled input, so clicking a button on screen does not also attack.
func _unhandled_input(event: InputEvent) -> void:
	if not input_action or not InputMap.has_action(input_action) or not event.is_action_pressed(input_action):
		return
	# A held trigger or stick sends many events. Only the first one is a press.
	if event is InputEventJoypadMotion and not Input.is_action_just_pressed(input_action):
		return
	if _can_act():
		request_attack()


func _can_act() -> bool:
	var knockback: CombatKnockback = Util.find(get_parent(), CombatKnockback)
	var health: CombatHealth = Util.find(get_parent(), CombatHealth)
	return not (knockback and knockback.is_stunned) and not (health and health.is_dead)


## Call when the attack button is pressed. Starts now, or as soon as the current attack allows.
func request_attack() -> void:
	_buffer_left = maxf(buffer_time, 0.0)
	if not is_attacking or _can_chain():
		_start_next()


## Plays a one-off attack, such as a dash attack, replacing the current one
## and ending the combo. Returns false if it cannot be played.
func play_attack(attack: CombatAttack) -> bool:
	if not _can_play(attack):
		return false
	cancel()
	# A signal handler may already have started something else.
	if is_attacking:
		return false
	_begin(attack)
	return true


## Stops the attack, forgets any buffered press and ends the combo. The animation is left as it is.
func cancel() -> void:
	_buffer_left = 0.0
	if is_attacking:
		_finish(true)
	else:
		_end_combo()


func _process(delta: float) -> void:
	if is_attacking:
		_update_attack()
	elif _reset_left > 0.0:
		_reset_left -= delta
		if _reset_left <= 0.0:
			_end_combo()

	if _buffer_left > 0.0:
		_buffer_left -= delta


func _update_attack() -> void:
	var attack := current_attack
	if _animation_ended or _player_looped():
		var last_frame := _last_frame()
		_advance_to(last_frame)
		if attack.active_start > last_frame:
			Util.warn(self, "'%s' ends on frame %d, before active_start %d, so it cannot hit." % [attack.animation, last_frame, attack.active_start])
		_finish(false)
	elif not _is_still_playing():
		_finish(true)
		return
	else:
		_advance_to(_current_frame())

	# Signal handlers may have changed what is going on.
	var same_attack := current_attack == attack and _can_chain()
	if _buffer_left > 0.0 and (not is_attacking or same_attack):
		_start_next()


func _can_chain() -> bool:
	if current_attack.chain_from < 0 or _frame < current_attack.chain_from:
		return false
	var is_last_of_combo := combo_index >= 0 and combo_index >= attacks.size() - 1
	return not is_last_of_combo or loop_combo


func _start_next() -> void:
	_buffer_left = 0.0
	var index := combo_index + 1
	if index >= attacks.size():
		index = 0

	var next: CombatAttack = attacks[index] if index < attacks.size() else null
	if not _can_play(next):
		if not is_attacking:
			_end_combo()
		return

	if is_attacking:
		attack_finished.emit(_close_current(), false)
		if is_attacking:
			return
	combo_index = index
	_begin(next)


func _begin(attack: CombatAttack) -> void:
	current_attack = attack
	_reset_left = 0.0
	_frame = -1
	_player_time = 0.0
	_animation_ended = false
	_window_opened = false
	_connect_animation()

	# Stop first so the same animation twice in a row restarts.
	if is_instance_valid(sprite):
		sprite.stop()
		sprite.play(attack.animation)
	else:
		player.stop()
		player.play(attack.animation)

	_advance_to(0)
	attack_started.emit(attack)


func _finish(interrupted: bool) -> void:
	var attack := _close_current()
	var combo_continues := not interrupted and combo_index >= 0 and (loop_combo or combo_index < attacks.size() - 1)
	_reset_left = combo_reset_time if combo_continues else 0.0
	if interrupted:
		_buffer_left = 0.0
	attack_finished.emit(attack, interrupted)
	if not is_attacking and _reset_left <= 0.0 and not (combo_continues and _buffer_left > 0.0):
		_end_combo()


# Returns the attack that was closed.
func _close_current() -> CombatAttack:
	var attack := current_attack
	current_attack = null
	if _window_opened and is_instance_valid(hitbox):
		hitbox.deactivate()
	return attack


func _end_combo() -> void:
	_reset_left = 0.0
	if combo_index < 0:
		return
	combo_index = -1
	combo_ended.emit()


# Handles every frame up to this one, so a slow computer that skips
# animation frames still opens the damage window.
func _advance_to(frame: int) -> void:
	if frame <= _frame:
		return
	_frame = frame

	var attack := current_attack
	if not is_instance_valid(hitbox) or attack.active_end < attack.active_start:
		return
	if not _window_opened and frame >= attack.active_start:
		_window_opened = true
		hitbox.activate(attack)
	if _window_opened and frame > attack.active_end:
		hitbox.deactivate()


func _current_frame() -> int:
	if is_instance_valid(sprite):
		return sprite.frame
	return floori(player.current_animation_position * player_fps + 0.001)


func _last_frame() -> int:
	var animation := current_attack.animation
	if is_instance_valid(sprite):
		if sprite.sprite_frames and sprite.sprite_frames.has_animation(animation):
			return sprite.sprite_frames.get_frame_count(animation) - 1
	elif is_instance_valid(player) and player.has_animation(animation):
		return floori(player.get_animation(animation).length * player_fps + 0.001)
	return _frame


func _is_still_playing() -> bool:
	if is_instance_valid(sprite):
		return sprite.is_playing() and sprite.animation == current_attack.animation
	return is_instance_valid(player) and player.is_playing() and player.current_animation == current_attack.animation


# AnimationPlayer has no loop signal, so watch for its time jumping back.
func _player_looped() -> bool:
	if is_instance_valid(sprite) or not _is_still_playing():
		return false
	var time := player.current_animation_position
	var jumped_back := time < _player_time
	_player_time = time
	if not jumped_back or player.get_animation(current_attack.animation).loop_mode == Animation.LOOP_NONE:
		return false
	_warn_loop()
	return true


func _can_play(attack: CombatAttack) -> bool:
	if not attack:
		Util.warn(self, "There is no attack to play. Check attacks for empty slots.")
		return false

	if is_instance_valid(sprite):
		var frames := sprite.sprite_frames
		if (not frames or not frames.has_animation(attack.animation)
				or frames.get_frame_count(attack.animation) == 0 or frames.get_animation_speed(attack.animation) <= 0.0):
			Util.warn(self, "Sprite has no playable animation '%s'." % attack.animation)
			return false
		return true

	if not is_instance_valid(player) or not player.has_animation(attack.animation):
		Util.warn(self, "Player is missing or has no animation '%s'." % attack.animation)
		return false
	return true


func _connect_animation() -> void:
	if is_instance_valid(sprite):
		if not sprite.animation_finished.is_connected(_on_sprite_finished):
			sprite.animation_finished.connect(_on_sprite_finished)
			sprite.animation_looped.connect(_on_sprite_looped)
	elif not player.animation_finished.is_connected(_on_player_finished):
		player.animation_finished.connect(_on_player_finished)


# These only take note. The attack ends in _process, after the animation
# node has finished its own update.
# They do not look at the sprite's animation, because another handler of the
# same signal may already have switched it back to idle.
func _on_sprite_finished() -> void:
	if is_attacking:
		_animation_ended = true


func _on_sprite_looped() -> void:
	if not is_attacking:
		return
	_warn_loop()
	_animation_ended = true


func _on_player_finished(animation: StringName) -> void:
	if is_attacking and animation == current_attack.animation:
		_animation_ended = true


func _warn_loop() -> void:
	if not _warned_loop:
		Util.warn(self, "Attack animation '%s' loops. It is ended after one pass; turn looping off." % current_attack.animation)
	_warned_loop = true
