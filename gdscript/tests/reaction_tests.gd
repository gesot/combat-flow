extends RefCounted

const Context := preload("test_context.gd")
const LANDED := CombatHit.Result.LANDED

var _push := Context.attack({"knockback": Vector2(100, -50), "hitstun": 0.1})


func test_knockback_and_stun(t: Context) -> void:
	var target := t.target()
	var knock: CombatKnockback = t.add(CombatKnockback.new(), target.body)
	var started := t.count(knock.stun_started)
	var ended := t.count(knock.stun_ended)
	target.hurtbox.receive_hit(Context.hit(_push))
	t.equal(Vector2(100, -50), target.body.velocity, "velocity")
	t.check(knock.is_stunned, "stunned")
	await t.physics(9)
	t.check(not knock.is_stunned, "recovered")
	t.equal(1, started.times, "stun_started count")
	t.equal(1, ended.times, "stun_ended count")


func test_hit_without_attack(t: Context) -> void:
	var target := t.target()
	var knock: CombatKnockback = t.add(CombatKnockback.new(), target.body)
	var hit := Context.hit(null)
	hit.knockback = Vector2(100, -50)
	t.equal(LANDED, target.hurtbox.receive_hit(hit), "result")
	t.equal(Vector2(100, -50), target.body.velocity, "velocity")
	t.check(not knock.is_stunned, "no stun")


func test_resistance(t: Context) -> void:
	var target := t.target()
	t.add(Context.fill(CombatKnockback.new(), {"resistance": 0.5}), target.body)
	target.hurtbox.receive_hit(Context.hit(_push))
	t.equal(Vector2(50, -25), target.body.velocity, "half")
	var boss := t.target()
	var knock: CombatKnockback = t.add(Context.fill(CombatKnockback.new(), {"resistance": 1.0}), boss.body)
	boss.hurtbox.receive_hit(Context.hit(_push))
	t.equal(Vector2.ZERO, boss.body.velocity, "none")
	t.check(not knock.is_stunned, "no stun")


func test_stun_cancels_attack(t: Context) -> void:
	var target := t.target()
	var frames := SpriteFrames.new()
	frames.add_frame("default", PlaceholderTexture2D.new())
	frames.set_animation_loop("default", false)
	frames.set_animation_speed("default", 1)
	var combo := CombatComboController.new()
	combo.sprite = t.add(Context.fill(AnimatedSprite2D.new(), {"sprite_frames": frames}), target.body)
	combo.hitbox = t.hitbox(target.body)
	combo.attacks.append(Context.attack({"animation": &"default"}))
	t.add(combo, target.body)
	t.add(Context.fill(CombatKnockback.new(), {"combo_controller": combo}), target.body)
	combo.request_attack()
	target.hurtbox.receive_hit(Context.hit(CombatAttack.new()))
	t.check(combo.is_attacking, "a hit without stun does not cancel")
	target.hurtbox.receive_hit(Context.hit(_push))
	t.check(not combo.is_attacking, "stun cancels")
	await t.frames(1)


# Top-down: no gravity, pushed straight away from the attacker.
func test_radial_knockback(t: Context) -> void:
	var box := t.hitbox(t.add(CharacterBody2D.new()))
	var target := t.target(Vector2(0, -10))
	t.add(CombatKnockback.new(), target.body)
	box.activate(Context.attack({"knockback": Vector2(80, 0), "knockback_mode": CombatAttack.KnockbackMode.RADIAL}))
	await t.physics(4)
	t.check(target.body.velocity.is_equal_approx(Vector2(0, -80)), "velocity %s" % target.body.velocity)


func test_hitstop_overlap_restores_once(t: Context) -> void:
	Engine.time_scale = 0.8
	CombatHitstop.request(0.1)
	t.equal(CombatHitstop.scale, Engine.time_scale, "slowed")
	await t.frames(3)
	CombatHitstop.request(0.2)
	CombatHitstop.request(0.01)
	await t.frames(8)
	t.check(CombatHitstop.is_active, "extended to the latest end")
	await t.frames(7)
	t.check(not CombatHitstop.is_active, "ended")
	t.equal(0.8, Engine.time_scale, "original speed")


func test_hitstop_while_paused_and_disabled(t: Context) -> void:
	CombatHitstop.request(0.05)
	t.tree.paused = true
	await t.frames(8)
	t.equal(1.0, Engine.time_scale, "restored while paused")
	CombatHitstop.request(0.5)
	CombatHitstop.enabled = false
	t.equal(1.0, Engine.time_scale, "disabling restores")
	CombatHitstop.request(0.5)
	t.equal(1.0, Engine.time_scale, "disabled")


func test_hitstop_keeps_game_speed_change(t: Context) -> void:
	CombatHitstop.request(0.05)
	Engine.time_scale = 0.5 # the game starts slow motion
	await t.frames(8)
	t.equal(0.5, Engine.time_scale, "game's choice kept")


func test_landed_hit_triggers_hitstop(t: Context) -> void:
	var box := t.hitbox(t.add(CharacterBody2D.new()))
	var target := t.target()
	var attack := Context.attack({"hitstop": 0.1})
	target.hurtbox.invulnerable = true
	box.activate(attack)
	await t.physics(4)
	t.check(not CombatHitstop.is_active, "blocked hit does not")
	target.hurtbox.invulnerable = false
	box.activate(attack)
	await t.physics(3)
	t.check(CombatHitstop.is_active, "landed hit does")


func test_flash_overlap_restores_original(t: Context) -> void:
	var target := t.target()
	target.body.modulate = Color.BLUE
	var flash: CombatFlash = t.add(CombatFlash.new(), target.body)
	target.hurtbox.receive_hit(Context.hit(_push))
	t.equal(flash.color, target.body.modulate, "tinted")
	await t.frames(4)
	target.hurtbox.receive_hit(Context.hit(_push))
	await t.frames(4)
	t.equal(flash.color, target.body.modulate, "still tinted")
	await t.frames(5)
	t.equal(Color.BLUE, target.body.modulate, "original")


func test_freed_listeners_do_not_break_hits(t: Context) -> void:
	var target := t.target()
	var connections := func() -> int: return target.hurtbox.hurt.get_connections().size()
	var before: int = connections.call()
	t.add(CombatFlash.new(), target.body).queue_free()
	t.add(CombatKnockback.new(), target.body).queue_free()
	t.equal(before + 2, connections.call(), "connected")
	await t.frames(2)
	t.equal(before, connections.call(), "connections left")
	t.equal(LANDED, target.hurtbox.receive_hit(Context.hit(_push)), "result")
