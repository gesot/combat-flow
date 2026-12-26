extends RefCounted
# Attack animations are 6 frames at 30 fps, so 2 ticks per frame and 12 per attack.

const Context := preload("test_context.gd")


class Rig:
	var combo := CombatComboController.new()
	var sprite: AnimatedSprite2D
	var player: AnimationPlayer
	var hitbox: CombatHitbox
	var target: CombatHealth
	var events: Array[String] = []


func _attack(animation: StringName, start := 2, end := 3, chain := 4) -> CombatAttack:
	return Context.attack({"animation": animation, "active_start": start, "active_end": end, "chain_from": chain})


func _make(t: Context, player := false, attacks: Array[CombatAttack] = [], looping := false, fps := 30.0) -> Rig:
	if attacks.is_empty():
		attacks = [_attack(&"a"), _attack(&"b"), _attack(&"c")]
	var rig := Rig.new()
	var body := t.add(CharacterBody2D.new())
	rig.hitbox = t.hitbox(body)
	rig.combo.hitbox = rig.hitbox
	rig.combo.player_fps = fps
	rig.combo.attacks.append_array(attacks)
	if player:
		var library := AnimationLibrary.new()
		for animation: StringName in [&"a", &"b", &"c", &"idle"]:
			library.add_animation(animation, Context.fill(Animation.new(), {
				"length": 6.0 / fps, "loop_mode": Animation.LOOP_LINEAR if looping else Animation.LOOP_NONE}))
		rig.player = t.add(AnimationPlayer.new(), body)
		rig.player.add_animation_library(&"", library)
		rig.combo.player = rig.player
	else:
		var frames := SpriteFrames.new()
		for animation: StringName in [&"a", &"b", &"c", &"idle"]:
			frames.add_animation(animation)
			frames.set_animation_speed(animation, fps)
			frames.set_animation_loop(animation, looping or animation == &"idle")
			for i in 6:
				frames.add_frame(animation, PlaceholderTexture2D.new())
		rig.sprite = t.add(Context.fill(AnimatedSprite2D.new(), {"sprite_frames": frames}), body)
		rig.combo.sprite = rig.sprite
	t.add(rig.combo, body)
	rig.target = t.target(Vector2.ZERO, 100).health
	var events := rig.events
	rig.combo.attack_started.connect(func(attack: CombatAttack) -> void: events.append("+" + attack.animation))
	rig.combo.attack_finished.connect(func(attack: CombatAttack, interrupted: bool) -> void:
		events.append(("!" if interrupted else "-") + attack.animation))
	rig.combo.combo_ended.connect(func() -> void: events.append("end"))
	return rig


func _expect(t: Context, rig: Rig, expected: String) -> void:
	t.equal(expected, " ".join(rig.events), "events")


func _three_hits(t: Context, player: bool) -> void:
	var rig := _make(t, player)
	await t.physics(3)
	rig.combo.request_attack()
	t.check(rig.combo.is_attacking and rig.combo.combo_index == 0, "starts immediately")
	for i in 40:
		if rig.combo.combo_index in [0, 1]:
			rig.combo.request_attack()
		await t.frames(1)
	_expect(t, rig, "+a -a +b -b +c -c end")
	t.equal(97, rig.target.current, "three hits")
	t.check(not rig.combo.is_attacking and rig.combo.combo_index == -1, "back to rest")


func test_three_hits_sprite(t: Context) -> void:
	await _three_hits(t, false)


func test_three_hits_player(t: Context) -> void:
	await _three_hits(t, true)


func _active_frames(t: Context, player: bool) -> void:
	var rig := _make(t, player)
	await t.frames(3)
	rig.combo.request_attack()
	var first := -1
	var last := -1
	for i in 20:
		await t.frames(1)
		if not rig.hitbox.is_active:
			continue
		if first < 0:
			first = i
		last = i
	t.check(first >= 3 and first <= 5, "opens around tick 4, got %d" % first)
	t.check(last - first >= 2 and last - first <= 4, "open about 4 ticks, got %d" % (last - first + 1))


func test_active_frames_sprite(t: Context) -> void:
	await _active_frames(t, false)


func test_active_frames_player(t: Context) -> void:
	await _active_frames(t, true)


func test_chain_waits_for_animation_end(t: Context) -> void:
	var rig := _make(t, false, [_attack(&"a", 2, 3, -1), _attack(&"b")])
	rig.combo.buffer_time = 1.0
	rig.combo.request_attack()
	rig.combo.request_attack()
	await t.frames(9)
	_expect(t, rig, "+a")
	await t.frames(6)
	_expect(t, rig, "+a -a +b")


func test_buffer_expires(t: Context) -> void:
	var rig := _make(t)
	rig.combo.buffer_time = 0.05
	rig.combo.request_attack()
	rig.combo.request_attack()
	await t.frames(20)
	_expect(t, rig, "+a -a")


func test_reset_counts_from_attack_end(t: Context) -> void:
	var rig := _make(t)
	rig.combo.combo_reset_time = 0.15 # shorter than the 0.2 s attack
	rig.combo.request_attack()
	await t.frames(17)
	_expect(t, rig, "+a -a")
	rig.combo.request_attack()
	t.equal(1, rig.combo.combo_index, "continues")
	await t.frames(30)
	_expect(t, rig, "+a -a +b -b end")
	rig.combo.request_attack()
	t.equal(0, rig.combo.combo_index, "starts over")


func test_loop_combo(t: Context) -> void:
	var rig := _make(t, false, [_attack(&"a"), _attack(&"b")])
	rig.combo.loop_combo = true
	for i in 22:
		rig.combo.request_attack()
		await t.frames(1)
	_expect(t, rig, "+a -a +b -b +a")


func test_last_attack_plays_out_without_loop(t: Context) -> void:
	var rig := _make(t, false, [_attack(&"a")])
	rig.combo.request_attack()
	await t.frames(9)
	rig.combo.request_attack()
	_expect(t, rig, "+a")
	await t.frames(6)
	_expect(t, rig, "+a -a end +a")


# The first window is still open when the next attack, open from frame 0, begins.
func test_chain_between_open_windows_hits_twice(t: Context) -> void:
	var rig := _make(t, false, [_attack(&"a", 0, 5, 2), _attack(&"a", 0, 5, 2)])
	await t.physics(3)
	rig.combo.request_attack()
	rig.combo.request_attack()
	await t.frames(14)
	t.check(rig.combo.is_attacking, "the same animation starts again from its first frame")
	await t.frames(6)
	t.equal(98, rig.target.current, "hp")


func _external_change(t: Context, player: bool) -> void:
	var rig := _make(t, player)
	var animator: Node = rig.player if player else rig.sprite
	rig.combo.request_attack()
	await t.frames(3)
	animator.play("idle")
	await t.frames(2)
	_expect(t, rig, "+a !a end")
	rig.events.clear()
	rig.combo.request_attack()
	await t.frames(3)
	animator.stop()
	await t.frames(2)
	_expect(t, rig, "+a !a end")
	t.check(not rig.hitbox.is_active, "box closed")


func test_external_change_sprite(t: Context) -> void:
	await _external_change(t, false)


func test_external_change_player(t: Context) -> void:
	await _external_change(t, true)


func test_freed_sprite_ends_attack(t: Context) -> void:
	var rig := _make(t)
	rig.combo.request_attack()
	await t.frames(2)
	rig.sprite.free()
	await t.frames(2)
	t.check(not rig.combo.is_attacking, "not stuck")
	rig.combo.request_attack()
	t.check(not rig.combo.is_attacking, "refuses")


func _looping(t: Context, player: bool) -> void:
	var rig := _make(t, player, [], true)
	rig.combo.request_attack()
	await t.frames(16)
	_expect(t, rig, "+a -a")
	await t.physics(3)
	t.equal(99, rig.target.current, "one hit")


func test_looping_animation_sprite(t: Context) -> void:
	await _looping(t, false)


func test_looping_animation_player(t: Context) -> void:
	await _looping(t, true)


# Very common in user scripts: go back to idle when an animation finishes.
func test_idle_on_animation_finished(t: Context) -> void:
	for player: bool in [false, true]:
		var rig := _make(t, player)
		if player:
			rig.player.animation_finished.connect(func(_animation: StringName) -> void: rig.player.play("idle"))
		else:
			rig.sprite.animation_finished.connect(func() -> void: rig.sprite.play("idle"))
		rig.combo.request_attack()
		await t.frames(16)
		_expect(t, rig, "+a -a")


# The whole attack takes less than one frame, like a long hitch.
func _hitch(t: Context, player: bool) -> void:
	var rig := _make(t, player, [], false, 1000.0)
	await t.physics(3)
	rig.combo.request_attack()
	await t.physics(6)
	t.equal(99, rig.target.current, "hp")


func test_hitch_sprite(t: Context) -> void:
	await _hitch(t, false)


func test_hitch_player(t: Context) -> void:
	await _hitch(t, true)


func test_bad_setup_does_not_crash(t: Context) -> void:
	var empty: CombatComboController = t.add(CombatComboController.new())
	empty.request_attack()
	t.check(not empty.play_attack(null), "null attack")
	await t.frames(2)
	t.check(not empty.is_attacking, "empty")

	var rig := _make(t, false, [_attack(&"missing"), null, _attack(&"a", 50, 60)])
	rig.combo.request_attack()
	t.check(not rig.combo.is_attacking, "missing animation")
	rig.combo.play_attack(rig.combo.attacks[2])
	rig.combo.hitbox = null
	await t.frames(20)
	t.check(not rig.combo.is_attacking, "finished")
	t.equal(100, rig.target.current, "window after the end never hits")


func test_cancel_and_play_attack(t: Context) -> void:
	var rig := _make(t)
	rig.combo.request_attack()
	rig.combo.request_attack()
	rig.combo.cancel()
	await t.frames(3)
	_expect(t, rig, "+a !a end")
	rig.events.clear()
	rig.combo.request_attack()
	t.check(rig.combo.play_attack(_attack(&"c")), "one-off plays")
	t.equal(-1, rig.combo.combo_index, "outside combo")
	await t.frames(6)
	rig.combo.request_attack()
	await t.frames(8)
	_expect(t, rig, "+a !a end +c -c +a")


func test_attack_again_from_finished_signal(t: Context) -> void:
	var rig := _make(t)
	rig.combo.attack_finished.connect(func(_attack_done: CombatAttack, _interrupted: bool) -> void:
		if rig.events.size() < 3:
			rig.combo.request_attack())
	rig.combo.request_attack()
	await t.frames(15)
	_expect(t, rig, "+a -a +b")


func _press(t: Context, input: InputEvent) -> void:
	Input.parse_input_event(input)
	await t.frames(2)


func _button(pressed: bool) -> InputEventAction:
	return Context.fill(InputEventAction.new(), {"action": &"attack", "pressed": pressed})


func _trigger(value: float) -> InputEventJoypadMotion:
	return Context.fill(InputEventJoypadMotion.new(), {"axis": JOY_AXIS_TRIGGER_RIGHT, "axis_value": value})


# Uses the demo project's "attack" action.
func test_input_action_attacks(t: Context) -> void:
	var rig := _make(t)
	await t.physics(3)
	await _press(t, _button(true))
	t.check(not rig.combo.is_attacking, "nothing happens when input_action is empty")
	await _press(t, _button(false))

	rig.combo.input_action = &"attack"
	await _press(t, _button(true))
	t.check(rig.combo.is_attacking, "attacks")
	await _press(t, _button(false))

	rig.combo.cancel()
	rig.combo.input_action = &"no_such_action"
	await _press(t, _button(true))
	t.check(not rig.combo.is_attacking, "an unknown action is ignored")
	await _press(t, _button(false))


func test_input_action_ignored_while_stunned_or_dead(t: Context) -> void:
	var rig := _make(t)
	rig.combo.input_action = &"attack"
	var body := rig.combo.get_parent()
	var health: CombatHealth = t.add(Context.fill(CombatHealth.new(), {"max_health": 2}), body)
	var hurtbox := t.hurtbox(body)
	var knockback: CombatKnockback = t.add(Context.fill(CombatKnockback.new(), {"combo_controller": rig.combo}), body)
	await t.physics(3)

	hurtbox.receive_hit(Context.hit(Context.attack({"hitstun": 0.2})))
	t.check(knockback.is_stunned, "stunned")
	await _press(t, _button(true))
	t.check(not rig.combo.is_attacking, "not while stunned")
	await _press(t, _button(false))

	await t.physics(20)
	await _press(t, _button(true))
	t.check(rig.combo.is_attacking, "after the stun")
	await _press(t, _button(false))

	rig.combo.cancel()
	hurtbox.receive_hit(Context.hit(CombatAttack.new(), 5))
	t.check(health.is_dead, "dead")
	await _press(t, _button(true))
	t.check(not rig.combo.is_attacking, "not while dead")
	await _press(t, _button(false))


# A half-pressed trigger keeps sending events while it moves.
func test_held_trigger_is_one_press(t: Context) -> void:
	const ACTION := &"test_trigger"
	InputMap.add_action(ACTION, 0.3)
	InputMap.action_add_event(ACTION, _trigger(1.0))
	var rig := _make(t)
	rig.combo.input_action = ACTION
	await t.physics(3)
	await _press(t, _trigger(0.5))
	t.check(rig.combo.is_attacking, "the first event attacks")
	for i in 25:
		await _press(t, _trigger(0.5 + i * 0.02))
	_expect(t, rig, "+a -a end")
	await _press(t, _trigger(0.0))
	InputMap.erase_action(ACTION)
