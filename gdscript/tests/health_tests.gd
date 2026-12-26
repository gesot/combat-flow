extends RefCounted

const Context := preload("test_context.gd")
const LANDED := CombatHit.Result.LANDED
const BLOCKED := CombatHit.Result.BLOCKED
const IGNORED := CombatHit.Result.IGNORED


func _hit(damage: int) -> CombatHit:
	return Context.hit(CombatAttack.new(), damage)


func _make(t: Context, invulnerability := 0.0) -> CombatHealth:
	return t.add(Context.fill(CombatHealth.new(), {"max_health": 5, "invulnerability_time": invulnerability}))


func test_damage_updates_and_signals(t: Context) -> void:
	var h := _make(t)
	var changed := t.count(h.health_changed)
	var damaged := t.count(h.damaged)
	t.equal(LANDED, h.apply_hit(_hit(2)), "result")
	t.equal(3, h.current, "hp")
	t.equal([3, 5], changed.last, "signal hp")
	t.equal(1, damaged.times, "damaged count")


func test_dies_once_and_clamps(t: Context) -> void:
	var h := _make(t)
	var died := t.count(h.died)
	h.apply_hit(_hit(99))
	t.equal(IGNORED, h.apply_hit(_hit(1)), "hit while dead")
	t.equal(0, h.current, "hp")
	t.equal(1, died.times, "died count")
	t.check(is_instance_valid(h) and not h.is_queued_for_deletion(), "not freed")


func test_negative_and_zero_damage(t: Context) -> void:
	var h := _make(t, 1.0)
	h.apply_hit(_hit(1))
	h.revive(3)
	var changed := t.count(h.health_changed)
	t.equal(LANDED, h.apply_hit(_hit(-4)), "negative lands")
	t.equal(LANDED, h.apply_hit(_hit(0)), "zero lands")
	t.equal(3, h.current, "hp")
	t.equal(0, changed.times, "health_changed count")
	t.check(not h.is_invulnerable, "no invulnerability")


func test_invulnerability_blocks_then_expires(t: Context) -> void:
	var h := _make(t, 0.1)
	h.apply_hit(_hit(1))
	t.equal(BLOCKED, h.apply_hit(_hit(1)), "during")
	await t.physics(9)
	t.equal(LANDED, h.apply_hit(_hit(1)), "after")
	t.equal(3, h.current, "hp")


func test_heal_and_revive(t: Context) -> void:
	var h := _make(t)
	h.apply_hit(_hit(3))
	h.heal(-5)
	t.equal(2, h.current, "negative heal")
	h.heal(9223372036854775807)
	t.equal(5, h.current, "clamped heal")
	h.apply_hit(_hit(5))
	h.heal(2)
	t.equal(0, h.current, "heal while dead")
	h.revive(2)
	t.equal(2, h.current, "revive amount")
	t.check(not h.is_dead, "alive")
	h.apply_hit(_hit(2))
	t.check(h.is_dead, "can die again")
	h.revive()
	t.equal(5, h.current, "full revive")


func test_lowering_max_clamps_current(t: Context) -> void:
	var h := _make(t)
	h.max_health = 3
	t.equal(3, h.current, "lowered")
	h.max_health = 8
	t.equal(3, h.current, "raising does not heal")
	h.max_health = -1
	t.equal(1, h.max_health, "minimum")


func test_knockback_modes(t: Context) -> void:
	var side := Context.attack({"knockback": Vector2(30, -40)})
	var radial := Context.attack({"knockback": Vector2(30, -40), "knockback_mode": CombatAttack.KnockbackMode.RADIAL})
	var zero := Vector2.ZERO
	t.equal(Vector2(30, -40), CombatHit.resolve_knockback(side, zero, Vector2(5, 90), zero), "side right")
	t.equal(Vector2(-30, -40), CombatHit.resolve_knockback(side, zero, Vector2(-5, 90), zero), "side left")
	t.equal(Vector2(-30, -40), CombatHit.resolve_knockback(side, zero, zero, Vector2.LEFT), "side same spot")
	t.check(CombatHit.resolve_knockback(radial, zero, Vector2(0, 7), zero).is_equal_approx(Vector2(0, 50)), "radial down")
	t.check(CombatHit.resolve_knockback(radial, zero, zero, Vector2.UP).is_equal_approx(Vector2(0, -50)), "radial same spot")
	t.check(CombatHit.resolve_knockback(radial, zero, zero, zero).is_equal_approx(Vector2(50, 0)), "radial no direction")
