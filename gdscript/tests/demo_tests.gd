extends RefCounted
# Plays the demo with simulated input. Set COMBAT_FLOW_SHOTS to a folder and run
# with a window to also save screenshots.

const Context := preload("test_context.gd")
const ARENA := preload("res://demo/arena.tscn")


func _shot(t: Context, title: String) -> void:
	var folder := OS.get_environment("COMBAT_FLOW_SHOTS")
	if not folder or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	t.world.get_viewport().get_texture().get_image().save_png("%s/%s.png" % [folder, title])


func _press(t: Context, action: StringName, ticks: int) -> void:
	Input.parse_input_event(Context.fill(InputEventAction.new(), {"action": action, "pressed": true}))
	await t.physics(ticks)
	Input.parse_input_event(Context.fill(InputEventAction.new(), {"action": action, "pressed": false}))
	await t.physics(1)


func _key(code: Key) -> InputEventKey:
	return Context.fill(InputEventKey.new(), {"physical_keycode": code, "pressed": true})


func _click(at: Vector2, pressed := true) -> InputEventMouseButton:
	return Context.fill(InputEventMouseButton.new(), {
		"button_index": MOUSE_BUTTON_LEFT, "pressed": pressed, "position": at, "global_position": at})


func _hit(damage: int, stun := 0.0) -> CombatHit:
	return Context.hit(Context.attack({"hitstun": stun}), damage)


func test_player_combo_hits_dummy_and_enemy_fights_back(t: Context) -> void:
	var arena := t.add(ARENA.instantiate())
	var dummy: CombatHealth = arena.get_node("Dummy/Health")
	var player: CharacterBody2D = arena.get_node("Player")
	var player_health: CombatHealth = arena.get_node("Player/Health")
	var enemy: CharacterBody2D = arena.get_node("Enemy")
	await t.physics(10)
	t.check(player.is_on_floor(), "player stands on the ground")
	await _shot(t, "1_start")

	await _press(t, &"move_right", 18)
	var heavy: Array[CombatHit] = []
	arena.get_node("Player/Hitbox").hit_landed.connect(func(hit: CombatHit) -> void:
		if hit.damage == 3:
			heavy.append(hit))
	for i in 40:
		if heavy:
			break
		await _press(t, &"attack", 1)
		await t.physics(2)
		if i == 2:
			await _shot(t, "2_combo")
	await _shot(t, "3_heavy")
	t.equal(1, heavy.size(), "heavy hits")
	t.equal(15, dummy.current, "dummy hp after 1 + 1 + 3")
	t.check(CombatHitstop.is_active, "hitstop")

	for i in 600:
		if player_health.current < player_health.max_health:
			break
		await t.physics(1)
	await _shot(t, "4_hurt")
	t.check(player_health.current < player_health.max_health, "enemy lands a hit")

	await t.physics(40)
	var enemy_health: CombatHealth = arena.get_node("Enemy/Health")
	enemy.position = Vector2(900, 440)
	await t.physics(20)
	t.check(enemy_health.current < enemy_health.max_health, "spikes hurt the enemy")
	await _shot(t, "5_spikes")


func test_death_and_respawn(t: Context) -> void:
	var arena := t.add(ARENA.instantiate())
	await t.physics(3)
	for who: String in ["Player", "Enemy", "Dummy", "Crate1"]:
		var hit := _hit(99)
		hit.knockback = Vector2(100, -100)
		arena.get_node(who + "/Hurtbox").receive_hit(hit)
		t.check(arena.get_node(who + "/Health").is_dead, who + " died")
	await t.physics(8)
	await _shot(t, "6_deaths")
	await t.physics(300)
	for who: String in ["Player", "Enemy", "Dummy", "Crate1"]:
		t.check(not arena.get_node(who + "/Health").is_dead, who + " came back")


# How often an animation jumped back to an earlier frame.
func _count_restarts(t: Context, sprite: AnimatedSprite2D, animation: StringName, ticks: int) -> int:
	var last := -1
	var restarts := 0
	for i in ticks:
		await t.physics(1)
		var frame := sprite.frame if sprite.animation == animation else -1
		if frame >= 0 and frame < last:
			restarts += 1
		last = frame
	return restarts


func test_death_and_hurt_animations_play_once(t: Context) -> void:
	for who: String in ["Player", "Enemy"]:
		var arena := t.add(ARENA.instantiate())
		var hurtbox: CombatHurtbox = arena.get_node(who + "/Hurtbox")
		var health: CombatHealth = arena.get_node(who + "/Health")
		var sprite: AnimatedSprite2D = arena.get_node(who + "/Sprite")
		await t.physics(5)
		hurtbox.receive_hit(_hit(1, 0.6))
		t.equal(0, await _count_restarts(t, sprite, &"hurt", 33), who + " hurt restarts")
		t.equal(&"hurt", sprite.animation, who + " is still stunned")
		t.check(not sprite.is_playing(), who + " holds the last hurt frame")

		health.revive() # clears invulnerability
		hurtbox.receive_hit(_hit(1, 0.6))
		t.check(sprite.is_playing() and sprite.frame == 0, who + " flinches again when hit during a stun")

		health.revive()
		hurtbox.receive_hit(_hit(99))
		t.equal(0, await _count_restarts(t, sprite, &"death", 85), who + " death restarts")
		t.equal(&"death", sprite.animation, who + " stays down")
		arena.queue_free()
		await t.physics(2)


func test_enemy_leaves_dead_player_alone(t: Context) -> void:
	var arena := t.add(ARENA.instantiate())
	var health: CombatHealth = arena.get_node("Player/Health")
	var swings := t.count(arena.get_node("Enemy/Combo").attack_started)
	await t.physics(3)
	arena.get_node("Player").position = Vector2(690, 449)
	arena.get_node("Player/Hurtbox").receive_hit(_hit(99))
	await t.physics(80)
	t.check(health.is_dead, "player is still dead")
	t.equal(0, swings.times, "swings at a dead player")

	health.revive()
	for i in 120:
		if swings.times == 0:
			await t.physics(1)
	t.check(swings.times > 0, "attacks again after the player is back")


func test_click_and_keys_attack(t: Context) -> void:
	var arena := t.add(ARENA.instantiate())
	var combo: CombatComboController = arena.get_node("Player/Combo")
	await t.physics(3)
	for press: InputEvent in [_click(Vector2(480, 300)), _key(KEY_Z), _key(KEY_J), _key(KEY_X)]:
		combo.cancel()
		t.tree.root.push_input(press)
		t.check(combo.is_attacking, "attacks with " + press.as_text())
		await t.physics(1)
	combo.cancel()
	var toggle: CheckButton = arena.get_node("%Hitstop")
	var at := toggle.get_global_rect().get_center()
	t.tree.root.push_input(_click(at), true)
	t.check(not combo.is_attacking, "clicking a switch does not attack")
	t.tree.root.push_input(_click(at, false), true)
	t.check(not toggle.button_pressed, "the switch was clicked")
	await t.physics(1)


# The blade is drawn up to 124 px away, so a target it touches must be hit.
func test_light_hits_reach_past_the_blade(t: Context) -> void:
	for side: int in [1, -1]:
		var arena := t.add(ARENA.instantiate())
		arena.get_node("Enemy").free()
		arena.get_node("Dummy").free()
		var player: CharacterBody2D = arena.get_node("Player")
		player.position = Vector2(480, 449)
		await t.physics(3)
		await _press(t, &"move_right" if side > 0 else &"move_left", 3)
		await t.physics(15)

		var counters := {}
		for at: int in [side, -side]:
			var target: CombatHurtbox = Context.fill(CombatHurtbox.new(), {"collision_layer": 4, "collision_mask": 0})
			var shape := Context.box()
			shape.shape.size = Vector2(20, 60)
			target.add_child(shape)
			target.position = player.position + Vector2(at * 140, -40) # near edge 130 px away
			counters[at] = t.count(target.hurt)
			arena.add_child(target)
		await t.physics(3)
		arena.get_node("Player/Combo").request_attack()
		await t.physics(20)
		t.equal([1, 0], [counters[side].times, counters[-side].times], "hits in front and behind, facing %d" % side)
		arena.queue_free()
		await t.physics(2)


# Knocked into the spikes with the player far away: take a hit or two, then get out.
func test_enemy_escapes_spikes(t: Context) -> void:
	for x: float in [870.0, 900.0, 940.0]:
		var arena := t.add(ARENA.instantiate())
		var enemy: CharacterBody2D = arena.get_node("Enemy")
		var hits := t.count(arena.get_node("Enemy/Health").damaged)
		var deaths := t.count(arena.get_node("Enemy/Health").died)
		await t.physics(3)
		enemy.position = Vector2(x, 449)
		await t.physics(600)
		t.check(hits.times in [1, 2] and deaths.times == 0,
				"from %d: %d hits, %d deaths, now at %d" % [x, hits.times, deaths.times, enemy.position.x])
		arena.queue_free()
		await t.physics(2)


func _wait_for_attack(t: Context, combo: CombatComboController, ticks: int) -> void:
	for i in ticks:
		if not combo.is_attacking:
			await t.physics(1)


func test_enemy_can_be_calmed(t: Context) -> void:
	var arena := t.add(ARENA.instantiate())
	var health: CombatHealth = arena.get_node("Player/Health")
	var combo: CombatComboController = arena.get_node("Enemy/Combo")
	arena.get_node("Player").position = Vector2(710, 449)
	await _wait_for_attack(t, combo, 60)
	t.check(combo.is_attacking, "attacks by default")

	t.tree.root.push_input(_key(KEY_4))
	t.check(not combo.is_attacking, "stops mid-swing")
	await _shot(t, "7_calm")
	await t.physics(300)
	t.equal(health.max_health, health.current, "player hp")
	t.equal(CombatHit.Result.LANDED, arena.get_node("Enemy/Hurtbox").receive_hit(_hit(1)), "can still be hit")

	t.tree.root.push_input(_key(KEY_4))
	await _wait_for_attack(t, combo, 120)
	t.check(combo.is_attacking, "attacks again")


func test_player_can_reach_crates(t: Context) -> void:
	var arena := t.add(ARENA.instantiate())
	var player: CharacterBody2D = arena.get_node("Player")
	player.position = Vector2(212, 445)
	await t.physics(5)
	Input.action_press("jump")
	await t.physics(10)
	Input.action_press("move_left")
	await t.physics(50)
	Input.action_release("jump")
	Input.action_release("move_left")
	t.check(player.is_on_floor() and player.position.y < 340.0, "on the platform, at %s" % player.position)


func test_toggles(t: Context) -> void:
	var arena := t.add(ARENA.instantiate())
	await t.physics(2)
	arena.get_node("%Hitstop").button_pressed = false
	arena.get_node("%Knockback").button_pressed = false
	arena.get_node("%Buffer").button_pressed = false
	t.check(not CombatHitstop.enabled, "hitstop")
	t.equal(1.0, arena.get_node("Enemy/Knockback").resistance, "knockback")
	t.equal(0.0, arena.get_node("Player/Combo").buffer_time, "buffer")
	arena.queue_free()
	await t.physics(2)
	t.check(CombatHitstop.enabled, "restored on exit")
