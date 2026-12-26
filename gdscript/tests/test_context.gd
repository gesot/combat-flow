extends RefCounted

var tree: SceneTree
var world := Node2D.new()
var failures: Array[String] = []


# A body with health and a hurtbox.
class Target:
	var body: CharacterBody2D
	var health: CombatHealth
	var hurtbox: CombatHurtbox


func _init(scene_tree: SceneTree) -> void:
	tree = scene_tree
	world.name = "World"


func check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func equal(expected: Variant, actual: Variant, what: String) -> void:
	if expected != actual:
		failures.append("%s: expected %s, got %s" % [what, expected, actual])


func physics(ticks: int) -> void:
	for i in ticks:
		await tree.physics_frame


func frames(count: int) -> void:
	for i in count:
		await tree.process_frame


func add(node: Node, parent: Node = null) -> Node:
	(parent if parent else world).add_child(node)
	return node


static func box(size := 20.0) -> CollisionShape2D:
	var node := CollisionShape2D.new()
	node.shape = RectangleShape2D.new()
	node.shape.size = Vector2(size, size)
	return node


static func attack(values := {}) -> CombatAttack:
	return fill(CombatAttack.new(), values)


static func hit(from: CombatAttack, damage := 1) -> CombatHit:
	var result := CombatHit.new()
	result.attack = from
	result.damage = damage
	result.knockback = from.knockback if from else Vector2.ZERO
	return result


# Sets several properties at once, and complains about a misspelled one.
static func fill(object: Object, values: Dictionary) -> Object:
	for key: String in values:
		assert(key in object, key)
		object.set(key, values[key])
	return object


func hurtbox(parent: Node, team := 0) -> CombatHurtbox:
	var node := CombatHurtbox.new()
	node.team = team
	node.add_child(box())
	return add(node, parent)


func hitbox(parent: Node, team := 0) -> CombatHitbox:
	var node := CombatHitbox.new()
	node.team = team
	node.add_child(box())
	return add(node, parent)


func target(position := Vector2.ZERO, hp := 10, team := 0) -> Target:
	var result := Target.new()
	result.body = add(fill(CharacterBody2D.new(), {"position": position}))
	result.health = add(fill(CombatHealth.new(), {"max_health": hp}), result.body)
	result.hurtbox = hurtbox(result.body, team)
	return result


# Counts how often a signal fires. Lambdas copy local numbers, so the count lives in an object.
func count(source: Signal) -> Counter:
	var counter := Counter.new()
	source.connect(func(...args: Array) -> void:
		counter.times += 1
		counter.last = args)
	return counter


class Counter:
	var times := 0
	var last := []
