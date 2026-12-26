extends RefCounted

const Context := preload("test_context.gd")

var _one := Context.attack()


# Attacker at the origin whose hitbox covers it.
func _attacker(t: Context, team := 0) -> CombatHitbox:
	return t.hitbox(t.add(CharacterBody2D.new()), team)


func test_hits_target_already_inside_once(t: Context) -> void:
	var box := _attacker(t)
	var target := t.target()
	var landed := t.count(box.hit_landed)
	await t.physics(5)
	t.equal(10, target.health.current, "inactive box")
	box.activate(_one)
	await t.physics(10)
	t.equal(9, target.health.current, "hp")
	t.equal(1, landed.times, "hit_landed count")
	box.deactivate()
	box.activate(_one)
	await t.physics(5)
	t.equal(8, target.health.current, "second activation")


func test_target_entering_late_is_hit(t: Context) -> void:
	var box := _attacker(t)
	var target := t.target(Vector2(200, 0))
	box.activate(_one)
	await t.physics(4)
	t.equal(10, target.health.current, "outside")
	target.body.position = Vector2.ZERO
	await t.physics(4)
	t.equal(9, target.health.current, "entered")


func test_two_hurtboxes_one_hit_best_wins(t: Context) -> void:
	var box := _attacker(t)
	var target := t.target()
	t.hurtbox(target.body).damage_multiplier = 3.0
	t.hurtbox(target.body).invulnerable = true
	box.activate(_one)
	await t.physics(5)
	t.equal(7, target.health.current, "highest multiplier, once")


func test_two_hurtboxes_without_health_one_hit(t: Context) -> void:
	var box := _attacker(t)
	var body := t.add(Node2D.new())
	var first := t.count(t.hurtbox(body).hurt)
	var second := t.count(t.hurtbox(body).hurt)
	box.activate(_one)
	await t.physics(5)
	t.equal(1, first.times + second.times, "hurt count")


func test_short_and_chained_windows_all_hit(t: Context) -> void:
	var box := _attacker(t)
	var target := t.target()
	await t.physics(3)
	box.activate(_one)
	box.deactivate()
	t.check(not box.is_active, "inactive")
	await t.physics(4)
	t.equal(9, target.health.current, "window shorter than a tick")
	box.activate(_one)
	box.activate(_one)
	box.deactivate()
	await t.physics(4)
	t.equal(7, target.health.current, "two windows in one tick")


func test_teams(t: Context) -> void:
	var box := _attacker(t, 1)
	var friend := t.target(Vector2.ZERO, 10, 1)
	var enemy := t.target(Vector2.ZERO, 10, 2)
	var neutral := t.target()
	box.activate(_one)
	await t.physics(4)
	t.equal(10, friend.health.current, "friend")
	t.equal(9, enemy.health.current, "enemy")
	t.equal(9, neutral.health.current, "neutral")


func test_never_hits_self(t: Context) -> void:
	var self_target := t.target()
	var flip := t.add(Node2D.new(), self_target.body)
	var nested := t.hurtbox(flip)
	t.equal(self_target.health, nested.health, "nested hurtbox finds health")
	var box := t.hitbox(t.add(Node2D.new(), flip))
	box.activate(_one)
	await t.physics(4)
	t.equal(10, self_target.health.current, "hp")


func test_blocked_once(t: Context) -> void:
	var box := _attacker(t)
	t.target().hurtbox.invulnerable = true
	var blocked := t.count(box.hit_blocked)
	var landed := t.count(box.hit_landed)
	box.activate(_one)
	await t.physics(6)
	t.equal(1, blocked.times, "hit_blocked count")
	t.equal(0, landed.times, "hit_landed count")


func test_rehit_interval(t: Context) -> void:
	var box := _attacker(t)
	box.rehit_interval = 0.1
	var target := t.target()
	box.activate(_one)
	await t.physics(1 + 1 + 6 * 3)
	t.check(target.health.current in [6, 7], "about every 6 ticks, hp %d" % target.health.current)


# Spikes dropped straight into a level: the level must not count as the attacker.
func test_start_active_directly_in_level(t: Context) -> void:
	var target := t.target(Vector2(-8, 0))
	var spikes := CombatHitbox.new()
	spikes.start_active = true
	spikes.default_attack = Context.attack({"knockback": Vector2(50, 0)})
	spikes.add_child(Context.box())
	var landed := t.count(spikes.hit_landed)
	t.add(spikes)
	spikes.owner = t.world
	await t.physics(4)
	t.equal(9, target.health.current, "hp")
	t.check(landed.times == 1 and landed.last[0].attacker == spikes, "attacker is the spikes")
	t.check(landed.times == 1 and landed.last[0].knockback.x < 0, "pushed away from the spikes")


# Turning around and attacking in the same tick must not hit behind.
func test_flipped_box_ignores_old_side(t: Context) -> void:
	await _flip_and_attack(t, false)
	await _flip_and_attack(t, true)


func _flip_and_attack(t: Context, from_process: bool) -> void:
	var body := t.add(CharacterBody2D.new())
	var box := t.hitbox(body)
	box.position = Vector2(40, 0)
	var right := t.target(Vector2(40, 0))
	var left := t.target(Vector2(-40, 0))
	await t.physics(4)
	if from_process:
		await t.frames(1)
	box.position = Vector2(-40, 0)
	box.activate(_one)
	box.deactivate()
	await t.physics(4)
	t.equal(10, right.health.current, "behind")
	t.equal(9, left.health.current, "in front")
	body.free()
	right.body.free()
	left.body.free()


func test_freeing_inside_signals_is_safe(t: Context) -> void:
	var box := _attacker(t)
	var a := t.target()
	var b := t.target()
	# Whichever is hit first removes the other immediately.
	var freed: Array[int] = []
	var remove := func(_hit: CombatHit, other: Context.Target) -> void:
		if is_instance_valid(other.body):
			other.body.free()
			freed.append(1)
	a.hurtbox.hurt.connect(remove.bind(b))
	b.hurtbox.hurt.connect(remove.bind(a))
	box.activate(_one)
	await t.physics(4)
	t.equal(1, freed.size(), "only the first target was hit")

	var c := t.target()
	c.hurtbox.hurt.connect(func(hit: CombatHit) -> void: hit.attacker.queue_free())
	box.activate(_one)
	await t.physics(4)
	t.equal(9, c.health.current, "hit before attacker was freed")
	t.check(not is_instance_valid(box), "attacker freed")


# GDScript only: Godot itself crashes if the box is touched again after this.
func test_freeing_the_attacker_at_once_is_safe(t: Context) -> void:
	for from_target: bool in [true, false]:
		var box := _attacker(t)
		var body := box.get_parent()
		var target := t.target()
		var free_attacker := func(_hit: CombatHit) -> void: body.free()
		if from_target:
			target.hurtbox.hurt.connect(free_attacker)
		else:
			box.hit_landed.connect(free_attacker)
		box.activate(_one)
		box.activate(_one)
		await t.physics(4)
		t.equal(9, target.health.current, "hp")
		t.check(not is_instance_valid(box), "freed")
		target.body.free()


# Dying on spikes and respawning elsewhere must not cost a hit at the spawn point.
func test_respawn_away_from_spikes_is_not_hit(t: Context) -> void:
	var spikes := t.hitbox(t.world)
	spikes.rehit_interval = 0.01
	var target := t.target(Vector2.ZERO, 1)
	spikes.activate(_one)
	await t.physics(4)
	t.check(target.health.is_dead, "died on the spikes")
	for from_process: bool in [false, true]:
		target.body.position = Vector2.ZERO
		target.health.revive()
		await t.physics(4)
		t.check(target.health.is_dead, "reviving on the spikes still hurts")
		if from_process:
			await t.frames(1)
		target.body.position = Vector2(300, 0)
		target.health.revive()
		await t.physics(5)
		t.equal(1, target.health.current, "hp at the spawn point, from process: %s" % from_process)


func test_freed_projectile_owner_is_safe(t: Context) -> void:
	var shooter := t.add(Node2D.new())
	var bullet := t.hitbox(t.world)
	bullet.attacker = shooter
	var target := t.target()
	shooter.free()
	bullet.activate(_one)
	await t.physics(4)
	t.equal(9, target.health.current, "hp")


# A hitbox in front of an attacker at the origin, a target on each side.
class Turning:
	var box := CombatHitbox.new()
	var sprite := Sprite2D.new()
	var right: Context.Target
	var left: Context.Target

	func _init(t: Context, flipped := false) -> void:
		var body := t.add(CharacterBody2D.new())
		sprite.flip_h = flipped
		t.add(sprite, body)
		box.position = Vector2(40, 0)
		box.flip_with = sprite
		var shape := Context.box()
		shape.position = Vector2(10, 0)
		box.add_child(shape)
		t.add(box, body)
		right = t.target(Vector2(50, 0))
		left = t.target(Vector2(-50, 0))

	func hp() -> Array:
		return [right.health.current, left.health.current]


func test_flip_with_turns_the_box(t: Context) -> void:
	var rig := Turning.new(t)
	await t.physics(4)
	rig.sprite.flip_h = true
	await t.physics(4)
	t.equal(Vector2(-40, 0), rig.box.position, "box")
	rig.box.activate(_one)
	await t.physics(5)
	t.equal([10, 9], rig.hp(), "hits the left")
	rig.box.deactivate()
	rig.sprite.flip_h = false
	rig.box.activate(_one)
	await t.physics(5)
	t.equal([9, 9], rig.hp(), "turning and attacking at once hits only the right")
	t.equal(Vector2(40, 0), rig.box.position, "back")


func test_turning_during_an_attack_never_hits_the_old_side(t: Context) -> void:
	var rig := Turning.new(t)
	rig.right.body.position = Vector2(50, 300)
	await t.physics(4)
	rig.box.activate(_one)
	await t.physics(4)
	# Arrives on the right, and is noticed in the same tick as the attacker turns left.
	rig.right.body.position = Vector2(50, 0)
	await t.physics(1)
	rig.sprite.flip_h = true
	await t.physics(5)
	t.equal([10, 9], rig.hp(), "only the new side")


# Art drawn facing left is often flipped in the editor, with the box placed to match.
func test_flip_with_keeps_the_scenes_placement(t: Context) -> void:
	var rig := Turning.new(t, true)
	await t.physics(4)
	t.equal(Vector2(40, 0), rig.box.position, "as placed")
	rig.sprite.flip_h = false
	await t.physics(2)
	t.equal(Vector2(-40, 0), rig.box.position, "turned")


func test_flip_mirrors_rotation_and_polygons(t: Context) -> void:
	var body := t.add(Node2D.new())
	var sprite: AnimatedSprite2D = t.add(AnimatedSprite2D.new(), body)
	var box: CombatHitbox = Context.fill(CombatHitbox.new(), {"position": Vector2(10, 5), "rotation": 0.5, "flip_with": sprite})
	var polygon: CollisionPolygon2D = Context.fill(CollisionPolygon2D.new(), {
		"position": Vector2(3, 0), "rotation": 0.2, "polygon": PackedVector2Array([Vector2.ZERO, Vector2(30, 0), Vector2(0, 9)])})
	box.add_child(polygon)
	t.add(box, body)
	await t.physics(2)
	var tip := polygon.global_transform * polygon.polygon[1]
	sprite.flip_h = true
	await t.physics(2)
	var turned := polygon.global_transform * polygon.polygon[1]
	t.check(turned.distance_to(Vector2(-tip.x, tip.y)) < 0.01, "%s became %s" % [tip, turned])


func test_attack_chooses_its_shape(t: Context) -> void:
	var body := t.add(CharacterBody2D.new())
	var box := CombatHitbox.new()
	var near := Context.box()
	var far := Context.box()
	near.name = "Near"
	far.name = "Far"
	far.position = Vector2(100, 0)
	far.disabled = true
	box.add_child(near)
	box.add_child(far)
	t.add(box, body)
	var at_near := t.target().health
	var at_far := t.target(Vector2(100, 0)).health
	var landed := t.count(box.hit_landed)
	await t.physics(4)

	var strike := func(shape: StringName, near_hp: int, far_hp: int, what: String) -> void:
		box.activate(Context.attack({"hitbox_shape": shape}))
		await t.physics(4)
		box.deactivate()
		t.equal([near_hp, far_hp], [at_near.current, at_far.current], what)

	await strike.call(&"", 9, 10, "as in the scene")
	await strike.call(&"Far", 9, 9, "only far")
	t.equal(Vector2(100, 0), landed.last[0].position, "the hit is where the shape is")
	await strike.call(&"Near", 8, 9, "only near")
	await strike.call(&"Far", 8, 8, "far again")
	await strike.call(&"", 7, 8, "back to the scene")
	await strike.call(&"Typo", 6, 8, "an unknown name uses the scene")

	# A script that switches shapes itself is left alone.
	near.disabled = true
	far.disabled = false
	await t.physics(2)
	await strike.call(&"", 6, 7, "switched by a script")
